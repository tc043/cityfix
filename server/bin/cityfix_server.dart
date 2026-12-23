import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:cityfix_server/cityfix_server.dart';
import 'package:cityfix_server/src/accounts.dart' show randomId;
import 'package:cityfix_server/src/database.dart' show Transactions;
import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:shelf/shelf_io.dart' as io;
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
    ..addCommand(_Backup());
  try {
    await runner.run(arguments);
  } on UsageException catch (error) {
    stderr.writeln(error);
    exitCode = 64;
  } on _Problem catch (error) {
    stderr.writeln(error.message);
    exitCode = 1;
  }
}

class _Problem implements Exception {
  const _Problem(this.message);
  final String message;
}

abstract class _Command extends Command<void> {
  Database open() => openDatabase(globalResults!.option('data'));

  /// Does [change] for the user whose email is the first argument.
  Future<void> forUser(Future<void> Function(Database db, String id) change) async {
    if (argResults!.rest.isEmpty) usageException('Whose? Give an email address.');
    final email = argResults!.rest.first;
    final db = open();
    try {
      final row = db.first('SELECT id FROM users WHERE email = ?', [email]);
      if (row == null) throw _Problem('Nobody has registered with $email.');
      await change(db, row['id'] as String);
    } finally {
      db.close();
    }
  }
}

class _Serve extends _Command {
  _Serve() {
    argParser
      ..addOption(
        'port',
        help: 'PORT does the same.',
        defaultsTo: Platform.environment['PORT'] ?? '8080',
      )
      ..addOption(
        'host',
        help: 'Which network to answer. All of them by default.',
        defaultsTo: '0.0.0.0',
      )
      ..addOption('web', help: 'The folder with the app for browsers, from "flutter build web".')
      ..addFlag('behind-proxy', help: 'Another server passes the requests on, such as for HTTPS.');
  }

  @override
  String get name => 'serve';
  @override
  String get description => 'Starts the server.';

  @override
  Future<void> run() async {
    final options = argResults!;
    final port = int.tryParse(options.option('port')!);
    if (port == null) usageException('The port has to be a number.');
    final web = options.option('web');
    if (web != null && !File('$web/index.html').existsSync()) {
      throw _Problem('There is no app in $web. "flutter build web" makes it.');
    }
    final db = open();
    final handler = cityFixHandler(db, web: web, behindProxy: options.flag('behind-proxy'));
    final server = await io.serve(handler, options.option('host')!, port);
    server.autoCompress = true;
    stdout.writeln('CityFix answers at http://localhost:${server.port}');
    Future<void> stop(ProcessSignal _) async {
      await server.close();
      db.close();
      exit(0);
    }

    ProcessSignal.sigint.watch().listen(stop);
    if (!Platform.isWindows) ProcessSignal.sigterm.watch().listen(stop);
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
  Future<void> run() => forUser((db, id) async {
    final role = argResults!.rest.length == 2 ? argResults!.rest.last : '';
    if (!Role.values.any((known) => known.name == role)) usageException('Which role?');
    db.execute('UPDATE users SET role = ? WHERE id = ?', [role, id]);
    stdout.writeln('${argResults!.rest.first} is now: $role');
  });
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
  Future<void> run() async {
    if (argResults!.rest.length != 1) usageException('Where to?');
    final file = argResults!.rest.single;
    if (File(file).existsSync()) throw _Problem('$file is there already.');
    final db = open();
    try {
      db.execute('VACUUM INTO ?', [file]);
      stdout.writeln('Copied to $file.');
    } finally {
      db.close();
    }
  }
}
