import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:sqlite3/sqlite3.dart';

import 'database.dart';
import 'errors.dart';

const _hour = Duration(hours: 1);

/// How many of the daily backups are kept.
const _kept = 14;

/// The names of the daily backups. Nothing else in their folder is ever removed, but for what is
/// left of one that was stopped.
final _daily = RegExp(r'^cityfix-\d{4}-\d\d-\d\d\.db$');

/// Copies all that is in [db] to the file [target], also while the server runs. It overwrites and
/// removes nothing that was there before.
Future<void> backUp(Database db, String target) async {
  if (FileSystemEntity.typeSync(target) != FileSystemEntityType.notFound) {
    throw Problem('$target is there already.');
  }
  if (!File(target).parent.existsSync()) {
    throw Problem('There is no folder ${File(target).parent.path}.');
  }
  // If this is stopped half way, there is nothing that looks like a backup.
  final part = File('$target.part');
  if (FileSystemEntity.typeSync(part.path) != FileSystemEntityType.notFound) {
    throw Problem(
      '${part.path} is there already. If it is from a backup that was stopped, remove it.',
    );
  }
  makePrivateFile(part.path);
  try {
    await _copy(db, part);
    part.renameSync(target);
  } on Object catch (error) {
    _removePart(part);
    // What went wrong with the copy, the message says of the original: "not an error".
    if (error is SqliteException) throw Problem('No copy at $target: ${error.explanation}');
    rethrow;
  }
}

/// Copies 4 MB, four times a second, and has them on the disk before it goes on. "VACUUM INTO" is
/// quicker, but whatever the server writes meanwhile has to wait until the disk has all of it.
Future<void> _copy(Database db, File part) async {
  final copy = sqlite3.open(part.path);
  final file = part.openSync(mode: FileMode.append);
  // From here on, this sees nothing that others write. Or it would start again each time.
  db.execute('BEGIN');
  try {
    db.select('SELECT 1 FROM sqlite_schema');
    await for (final _ in db.backup(copy, nPage: 1024)) {
      file.flushSync();
    }
    // It copies what is broken too, and that would take the place of the good ones, day by day.
    final found = copy.select('PRAGMA quick_check(1)').single.values.single;
    if (found != 'ok') throw Problem('The database is damaged: $found');
  } finally {
    db.execute('ROLLBACK');
    copy.close();
    file.closeSync();
  }
}

/// Makes today's backup of the file [data] in [folder], if there is none, and removes the oldest
/// ones if there are too many.
Future<void> backUpToday(String data, String folder, {DateTime? now}) async {
  final time = now ?? DateTime.now();
  final target = '$folder/cityfix-${'$time'.split(' ').first}.db';
  if (!File(target).existsSync()) {
    // Opening it would make a new one, and its copy would look like a backup.
    if (!File(data).existsSync()) throw Problem('There is no file $data.');
    _files(folder, '.part').where((part) => _isLeftOver(part, time)).forEach(_removePart);
    final db = openAsItIs(data);
    try {
      await backUp(db, target);
    } finally {
      db.close();
    }
  }
  // By their names, and so by the day.
  final made = _files(folder).toList()..sort((a, b) => a.path.compareTo(b.path));
  for (final old in made.take(made.length <= _kept ? 0 : made.length - _kept)) {
    old.deleteSync();
  }
}

/// The daily backups in [folder], or those with [ending] after the name.
Iterable<File> _files(String folder, [String ending = '']) => !Directory(folder).existsSync()
    ? const []
    : Directory(folder).listSync(followLinks: false).whereType<File>().where((file) {
        final name = file.uri.pathSegments.last;
        return name.endsWith(ending) &&
            _daily.hasMatch(name.substring(0, name.length - ending.length));
      });

/// Whether [part] is from a backup that was stopped, such as by a power cut. One that is being
/// made grows all the time. What SQLite has not finished starts with zeros, or as a database of
/// CityFix does. Anything else is not ours, whatever its name.
bool _isLeftOver(File part, DateTime now) {
  if (now.difference(part.lastModifiedSync()) < _hour) return false;
  final file = part.openSync();
  try {
    final start = file.readSync(100);
    return start.every((byte) => byte == 0) ||
        start.length == 100 &&
            latin1.decode(start).startsWith('SQLite format 3\u0000') &&
            latin1.decode(start.sublist(68, 72)) == 'City';
  } finally {
    file.closeSync();
  }
}

/// With what SQLite has beside it.
void _removePart(File part) {
  for (final ending in ['', '-journal', '-wal', '-shm']) {
    final file = File('${part.path}$ending');
    if (file.existsSync()) file.deleteSync();
  }
}

/// Makes a backup of the file [data] in [folder] now, unless there is one of today, and then one
/// each day. One that fails is said, and tried again after an hour.
void backUpEveryDay(String data, String folder) {
  var busy = false;
  Future<void> look() async {
    if (busy) return;
    busy = true;
    try {
      await _apart(data, folder);
    } on Object catch (error) {
      final what = switch (error) {
        SqliteException() => error.message,
        FileSystemException() => '${error.message} ${error.path}: ${error.osError?.message}',
        _ => '$error',
      };
      stderr.writeln('The backup to $folder failed: $what\nThe next try is in an hour.');
    } finally {
      busy = false;
    }
  }

  unawaited(look());
  Timer.periodic(_hour, (_) => look());
}

/// Not on the thread that answers: it has to wait for the disk, and a folder in the network may
/// not answer at all.
Future<void> _apart(String data, String folder) => Isolate.run(() => backUpToday(data, folder));
