import 'dart:convert';
import 'dart:io';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'local_store.dart';
import 'no_store.dart';

/// Each entry takes the database one version further. Never change one that is on `main`: add
/// another, or the reports that wait on people's phones are lost.
const _versions = [
  '''
  CREATE TABLE waiting (
    number INTEGER PRIMARY KEY,
    id TEXT NOT NULL UNIQUE,
    owner TEXT NOT NULL,
    description TEXT NOT NULL,
    latitude REAL NOT NULL,
    longitude REAL NOT NULL,
    address TEXT,
    created_at INTEGER NOT NULL,
    photo BLOB,
    refused TEXT
  ) STRICT;

  CREATE TABLE seen (
    number INTEGER PRIMARY KEY,
    owner TEXT NOT NULL,
    report TEXT NOT NULL
  ) STRICT;
  ''',
];

LocalStore openInMemory() => SqliteStore(sqlite3.openInMemory());

Future<LocalStore> openStore() async {
  try {
    return openFile(await _path('cityfix.db'));
  } on Object {
    return NoStore();
  }
}

/// Opens the store in the file at [path]. One that can't be read is put aside, and one that can't
/// be written is left alone: then nothing is kept until the app starts again.
LocalStore openFile(String path) {
  try {
    return SqliteStore(sqlite3.open(path));
  } on SqliteException catch (error) {
    const broken = [SqlError.SQLITE_CORRUPT, SqlError.SQLITE_NOTADB];
    if (!broken.contains(error.resultCode)) return NoStore();
  } on _Unreadable {
    // As if it were broken.
  }
  try {
    _rename(path);
    _rename('$path-journal');
    return SqliteStore(sqlite3.open(path));
  } on Object {
    return NoStore();
  }
}

/// Renames a file of the app that can't be read, so that it can start with a new one.
Future<void> putAside(String name) async => _rename(await _path(name));

void _rename(String path) {
  final file = File(path);
  if (file.existsSync()) file.renameSync('$path.broken');
}

Future<String> _path(String name) async => '${(await getApplicationSupportDirectory()).path}/$name';

/// The file is broken, or a newer app wrote it.
class _Unreadable implements Exception {}

/// Keeps everything in SQLite. A photo is written in a few milliseconds, so nothing here waits.
class SqliteStore implements LocalStore {
  SqliteStore(this._db) {
    try {
      // On a computer, the app may be open twice.
      _db.execute('PRAGMA busy_timeout = 2000');
      if (_db.select('PRAGMA quick_check').first.values.first != 'ok') throw _Unreadable();
      if (_db.userVersion > _versions.length) throw _Unreadable();
      for (var next = _db.userVersion; next < _versions.length; next++) {
        _atOnce(() {
          _db.execute(_versions[next]);
          _db.userVersion = next + 1;
        });
      }
    } on Object {
      _db.close();
      rethrow;
    }
  }

  final Database _db;
  String? _owner;

  @override
  bool get keeps => true;

  @override
  List<NewReport> waiting(String owner) => [
    for (final row in _db.select('SELECT * FROM waiting WHERE owner = ? ORDER BY number', [owner]))
      NewReport(
        id: row['id'] as String,
        description: row['description'] as String,
        latitude: row['latitude'] as double,
        longitude: row['longitude'] as double,
        address: row['address'] as String?,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
        photo: row['photo'] as List<int>?,
      ),
  ];

  @override
  void addWaiting(String owner, NewReport report) => _db.execute(
    '''
    INSERT OR IGNORE INTO waiting
      (id, owner, description, latitude, longitude, address, created_at, photo)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ''',
    [
      report.id,
      owner,
      report.description,
      report.latitude,
      report.longitude,
      report.address,
      report.createdAt.millisecondsSinceEpoch,
      report.photo,
    ],
  );

  @override
  void removeWaiting(String id) => _db.execute('DELETE FROM waiting WHERE id = ?', [id]);

  @override
  Map<String, String> refused(String owner) => {
    for (final row in _db.select(
      'SELECT id, refused FROM waiting WHERE owner = ? AND refused IS NOT NULL',
      [owner],
    ))
      row['id'] as String: row['refused'] as String,
  };

  @override
  void setRefused(String id, String reason) =>
      _db.execute('UPDATE waiting SET refused = ? WHERE id = ?', [reason, id]);

  @override
  set owner(String? owner) {
    _owner = owner;
    _try(() => _db.execute('DELETE FROM seen WHERE owner IS NOT ?', [owner]));
  }

  @override
  List<Report> get seen {
    try {
      return [
        for (final row in _db.select('SELECT report FROM seen WHERE owner = ? ORDER BY number', [
          _owner,
        ]))
          Report.fromJson(jsonDecode(row['report'] as String) as Json),
      ];
    } on Object {
      // An older app wrote them in another way.
      return const [];
    }
  }

  @override
  set seen(List<Report> reports) {
    if (_owner == null) return;
    _try(
      () => _atOnce(() {
        _db.execute('DELETE FROM seen');
        for (final report in reports) {
          _db.execute('INSERT INTO seen (owner, report) VALUES (?, ?)', [
            _owner,
            jsonEncode(report.toJson()),
          ]);
        }
      }),
    );
  }

  @override
  void close() => _db.close();

  /// Does all of [change], or nothing if it throws.
  void _atOnce(void Function() change) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      change();
      _db.execute('COMMIT');
    } on Object {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// What the list showed can be loaded again, so a full disk is no reason to stop.
  void _try(void Function() write) {
    try {
      write();
    } on SqliteException {
      // As above.
    }
  }
}
