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
  String get file => globalResults!.option('data')!;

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

  /// Does [work] for the user whose email is the first argument.
  Future<void> forUser(FutureOr<void> Function(Database db, String id) work) {
    if (argResults!.rest.isEmpty) usageException('Whose? Give an email address.');
    final email = argResults!.rest.first;
    return withData((db) async {
      final row = db.first('SELECT id FROM users WHERE email = ?', [email]);
      if (row == null) throw Problem('Nobody has registered with $email.');
      await work(db, row['id'] as String);
    });
  }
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
      );
  }

  @override
  String get name => 'serve';
  @override
  String get description => 'Starts the server.';

  @override
  Future<void> run() async {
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
    final db = openDatabase(file);
    final HttpServer server;
    try {
      final handler = cityFixHandler(db, web: web, behindProxy: options.flag('behind-proxy'));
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
    final role = argResults!.rest.length == 2 ? argResults!.rest.last : null;
    if (!Role.values.any((known) => known.name == role)) usageException('Who, and which role?');
    return forUser((db, id) {
      db.execute('UPDATE users SET role = ? WHERE id = ?', [role, id]);
      stdout.writeln('${argResults!.rest.first} is now: $role');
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
  Future<void> run() => forUser((db, id) async {
    final password = randomId(9);
    await Accounts(db).setPassword(id, password);
    stdout.writeln('The new password is $password. They can change it in the app.');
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
    if (argResults!.rest.length != 1) usageException('Where to?');
    final target = argResults!.rest.single;
    if (FileSystemEntity.typeSync(target) != FileSystemEntityType.notFound) {
      throw Problem('$target is there already.');
    }
    if (!File(target).parent.existsSync()) {
      throw Problem('There is no folder ${File(target).parent.path}.');
    }
    return withData(open: openAsItIs, (db) {
      // If this is stopped half way, there is nothing that looks like a backup.
      final part = File('$target.part');
      if (part.existsSync()) part.deleteSync();
      db.execute('VACUUM INTO ?', [part.path]);
      part.renameSync(target);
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
    final db = openDatabase(file);
    try {
      final (people, password) = await addSample(db);
      stdout.writeln(
        [
          'Log in with the password $password as one of these:',
          for (final person in people) '  ${person.email.padRight(24)} ${person.role.name}',
        ].join('\n'),
      );
    } finally {
      db.close();
    }
  }
}
