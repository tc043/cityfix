import 'dart:async';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:cityfix_server/cityfix_server.dart';
import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:sqlite3/sqlite3.dart';

Future<void> main(List<String> arguments) async {
  final runner = CommandRunner<void>('cityfix_server', 'The CityFix server.')
    ..argParser.addOption(
      'data',
      help: 'The SQLite file with everything in it. The setting CITYFIX_DATA does the same.',
      defaultsTo: Platform.environment['CITYFIX_DATA'] ?? 'cityfix.db',
    )
    ..addCommand(_Serve())
    ..addCommand(_Role())
    ..addCommand(_ResetPassword())
    ..addCommand(_Remove())
    ..addCommand(_Backup())
    ..addCommand(_Sample());
  try {
    await runner.run(arguments);
  } on UsageException catch (error) {
    stderr.writeln(error);
    exitCode = 64;
  } on Problem catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  } on SqliteException catch (error) {
    stderr.writeln('The database can not do this: ${error.message}');
    exitCode = 1;
  } on FileSystemException catch (error) {
    stderr.writeln('${error.message} ${error.path}: ${error.osError?.message}');
    exitCode = 1;
  }
}

abstract class _Command extends Command<void> {
  String get file {
    final file = globalResults!.option('data')!;
    // SQLite would keep everything in a file without a name, and remove that at the end.
    if (file.trim().isEmpty) {
      throw const Problem(
        'The place of the data is blank. Say where it is, such as --data /var/cityfix.db',
      );
    }
    return file;
  }

  /// What was typed after the command. If that is not [count] words, [help] says what they are.
  List<String> words(int count, String help) {
    final words = argResults!.rest;
    if (words.length != count || words.any((word) => word.trim().isEmpty)) usageException(help);
    return words;
  }

  /// Does [work] with the database that is there. A wrong path would make a new one.
  Future<void> withData(
    FutureOr<void> Function(Database db) work, {
    Database Function(String path) open = openDatabase,
  }) async {
    if (!File(file).existsSync()) {
      throw Problem('There is no file $file. Say where it is, such as --data /var/cityfix.db');
    }
    final db = open(file);
    try {
      await work(db);
    } finally {
      db.close();
    }
  }

  /// Does [work] for the user with this [email]. Nobody has checked whose it is, so `who` says more
  /// about them.
  Future<void> forUser(
    String email,
    FutureOr<void> Function(Database db, String id, String who) work,
  ) => withData((db) async {
    final row = db.first('SELECT * FROM users WHERE email = ?', [email]);
    if (row == null) throw Problem('Nobody has registered with $email.');
    final day = '${DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int)}'.split(' ').first;
    final who = '${row['name']} (${row['email']}), registered on $day';
    // A name can have characters in it that tell a terminal what to do.
    await work(db, row['id'] as String, who.replaceAll(RegExp(r'\p{C}', unicode: true), '?'));
  });
}

class _Serve extends _Command {
  _Serve() {
    argParser
      ..addOption(
        'port',
        help: 'The setting PORT does the same.',
        defaultsTo: Platform.environment['PORT'] ?? '8080',
      )
      ..addOption(
        'host',
        help: 'Which network to answer: all of them, or only this computer with 127.0.0.1.',
        defaultsTo: '0.0.0.0',
      )
      ..addOption('web', help: 'The folder with the app for browsers, from "flutter build web".')
      ..addFlag(
        'behind-proxy',
        negatable: false,
        help: 'Another server passes the requests on, such as for HTTPS, and nobody gets past it.',
      )
      ..addOption(
        'area',
        help:
            'Where reports can be, in degrees: SOUTH,WEST,NORTH,EAST. Everywhere without it. The '
            'setting CITYFIX_AREA does the same.',
        defaultsTo: Platform.environment['CITYFIX_AREA'],
      )
      ..addOption(
        'contact',
        help:
            'How people reach you, such as an email address. Everyone can see it. The setting '
            'CITYFIX_CONTACT does the same.',
        defaultsTo: Platform.environment['CITYFIX_CONTACT'],
      );
  }

  @override
  String get name => 'serve';
  @override
  String get description => 'Starts the server.';

  @override
  Future<void> run() async {
    words(0, 'Only options come after "serve", such as --port 8080.');
    final options = argResults!;
    final host = options.option('host')!;
    final port = int.tryParse(options.option('port')!);
    if (port == null || port < 0 || port > 65535) {
      usageException('The port has to be a number up to 65535.');
    }
    final web = options.option('web');
    if (web != null && !File('$web/index.html').existsSync()) {
      throw Problem('There is no app in $web. "flutter build web" makes it.');
    }
    final area = _area(options.option('area'));
    final contact = options.option('contact')?.trim() ?? '';
    final db = openDatabase(file);
    final HttpServer server;
    try {
      final handler = cityFixHandler(
        db,
        web: web,
        behindProxy: options.flag('behind-proxy'),
        area: area,
        contact: contact.isEmpty ? null : contact,
      );
      server = await listen(handler, host, port);
    } on SocketException catch (error) {
      db.close();
      throw Problem(switch (error.osError?.errorCode) {
        // On Linux, macOS and Windows.
        98 ||
        48 ||
        10048 => 'Another program uses port $port. Stop it, or choose another port with --port.',
        _ => "Can't answer at $host, port $port: ${error.osError?.message ?? error.message}",
      });
    }
    final hasAdmin = db.first("SELECT 1 FROM users WHERE role = 'admin'") != null;
    stdout.writeln(
      'CityFix answers at http://localhost:${server.port}'
      '${hasAdmin ? '' : '\nNobody is an admin yet. Register in the app, then: role EMAIL admin'}',
    );

    Future<void> stop(ProcessSignal _) async {
      await server.close();
      // Whoever is being answered has five seconds.
      for (var i = 0; i < 50 && server.connectionsInfo().active > 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      db.close();
      exit(0);
    }

    unawaited(ProcessSignal.sigint.watch().first.then(stop));
    if (!Platform.isWindows) unawaited(ProcessSignal.sigterm.watch().first.then(stop));
  }

  static Area? _area(String? text) {
    if (text == null) return null;
    final sides = [for (final side in text.split(',')) double.tryParse(side.trim())];
    if (sides case [final south?, final west?, final north?, final east?]
        when south < north &&
            west != east &&
            checkPlace(south, west) == null &&
            checkPlace(north, east) == null) {
      return Area(south: south, west: west, north: north, east: east);
    }
    throw Problem(
      '"$text" is no area. It has to be SOUTH,WEST,NORTH,EAST in degrees, such as '
      '2.9,101.5,3.3,101.9 for Kuala Lumpur.',
    );
  }
}

class _Role extends _Command {
  @override
  String get name => 'role';
  @override
  String get description => 'Makes someone an admin, a moderator or a user again.';
  @override
  String get invocation => 'cityfix_server role EMAIL ${Role.values.map((r) => r.name).join('|')}';

  @override
  Future<void> run() {
    const help = 'Who, and which role?';
    final [email, role] = words(2, help);
    if (!Role.values.any((known) => known.name == role)) usageException(help);
    return forUser(email, (db, id, who) {
      db.execute('UPDATE users SET role = ? WHERE id = ?', [role, id]);
      stdout.writeln('$who, is now: $role');
    });
  }
}

class _ResetPassword extends _Command {
  @override
  String get name => 'reset-password';
  @override
  String get description => 'Gives someone who forgot their password a new one.';
  @override
  String get invocation => 'cityfix_server reset-password EMAIL';

  @override
  Future<void> run() => forUser(words(1, 'Whose? Give an email address.').single, (
    db,
    id,
    who,
  ) async {
    final password = randomId(9);
    await Accounts(db).setPassword(id, password);
    stdout.writeln(
      'The new password of $who:\n\n    $password\n\n'
      'They can change it in the app. After too many wrong ones, a right one counts only a quarter '
      'of an hour later.',
    );
  });
}

class _Remove extends _Command {
  _Remove() {
    argParser.addFlag('yes', negatable: false, help: 'Without it, this only says who that is.');
  }

  @override
  String get name => 'remove';
  @override
  String get description => 'Removes an account, with all that this person has written.';
  @override
  String get invocation => 'cityfix_server remove EMAIL [--yes]';

  @override
  Future<void> run() => forUser(words(1, 'Whom? Give an email address.').single, (db, id, who) {
    final has = db.first(
      'SELECT (SELECT count(*) FROM reports WHERE user_id = ?1) AS reports, '
      '(SELECT count(*) FROM comments WHERE user_id = ?1) AS comments',
      [id],
    )!;
    final all = '$who. Reports: ${has['reports']}, comments: ${has['comments']}.';
    if (!argResults!.flag('yes')) {
      throw Problem('This is $all\nWith --yes, all of it is removed for good.');
    }
    Accounts(db).remove(id);
    stdout.writeln('Removed $all');
  });
}

class _Backup extends _Command {
  @override
  String get name => 'backup';
  @override
  String get description => 'Copies everything to a file, also while the server runs.';
  @override
  String get invocation => 'cityfix_server backup FILE';

  @override
  Future<void> run() {
    final target = words(1, 'Where to?').single;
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
    return withData(open: openAsItIs, (db) {
      makePrivateFile(part.path);
      try {
        db.execute('VACUUM INTO ?', [part.path]);
        part.renameSync(target);
      } on Object {
        if (part.existsSync()) part.deleteSync();
        rethrow;
      }
      stdout.writeln('Copied to $target');
    });
  }
}

class _Sample extends _Command {
  @override
  String get name => 'sample';
  @override
  String get description => 'Fills an empty database with made-up reports, for trying CityFix out.';

  @override
  Future<void> run() async {
    words(0, 'Nothing comes after "sample".');
    final db = openDatabase(file);
    try {
      final (people, password) = await addSample(db);
      stdout.writeln(
        [
          'Log in with the password $password as one of these:',
          for (final PersonDetails(:account, :suspended) in people)
            '  ${account.email.padRight(24)} '
                '${suspended == null ? account.role.name : 'suspended, so this one gets no further'}',
        ].join('\n'),
      );
    } finally {
      db.close();
    }
  }
}
