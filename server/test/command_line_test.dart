@TestOn('!windows')
@Timeout(Duration(minutes: 2))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cityfix_server/cityfix_server.dart';
import 'package:test/test.dart';

import 'support.dart';

/// The real program, as people start it.
void main() {
  late Directory folder;
  late String program, data;
  final running = <Process>[];
  final errors = StringBuffer();

  setUpAll(() async {
    folder = Directory.systemTemp.createTempSync('cityfix');
    final built = await Process.run(Platform.resolvedExecutable, [
      'build',
      'cli',
      '--output',
      '${folder.path}/build',
    ]);
    expect(built.exitCode, 0, reason: '${built.stdout}${built.stderr}');
    program = '${folder.path}/build/bundle/bin/cityfix_server';
  });
  tearDownAll(() => folder.deleteSync(recursive: true));

  var count = 0;
  setUp(() => data = '${folder.path}/${count++}.db');
  tearDown(() {
    for (final process in running) {
      process.kill(ProcessSignal.sigkill);
    }
    running.clear();
    final said = '$errors';
    errors.clear();
    expect(said, isEmpty);
  });

  /// Runs a command to its end, and gives what it printed.
  Future<String> run(
    List<String> arguments,
    int exitCode,
    Object? words, {
    String? file,
    Map<String, String>? environment,
  }) async {
    final result = await Process.run(program, [
      ...['--data', file ?? data],
      ...arguments,
    ], environment: environment);
    final said = '${result.stdout}${result.stderr}'.trim();
    expect(said, isNot(anyOf(contains('#0'), contains('Unhandled'), contains('Exception'))));
    expect(said, words, reason: '$arguments');
    expect(result.exitCode, exitCode, reason: '$arguments');
    return said;
  }

  /// Starts the server, and gives it and a client for it.
  Future<(Process, CityFixClient)> serve({
    String? file,
    List<String> options = const [],
    Map<String, String>? environment,
  }) async {
    final process = await Process.start(program, [
      ...['--data', file ?? data, 'serve', '--port', '0', '--host', '127.0.0.1'],
      ...options,
    ], environment: environment);
    running.add(process);
    process.stderr.transform(utf8.decoder).listen(errors.write);
    final address = Completer<Uri>();
    process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      final found = RegExp(r'http://\S+').firstMatch(line);
      if (found != null) address.complete(Uri.parse(found[0]!));
    });
    final client = CityFixClient(await address.future);
    addTearDown(client.close);
    return (process, client);
  }

  Future<CityFixClient> join(CityFixClient server, String name) async {
    final user = CityFixClient(server.server);
    addTearDown(user.close);
    await user.register(name: name, email: '$name@example.org', password: 'password of $name');
    return user;
  }

  test('a role and a new password count at once, while the server runs', () async {
    final (_, server) = await serve();
    final ann = await join(server, 'ann');
    await ann.send(pothole('1'));
    await expectLater(ann.setStatus(reportId('1'), ReportStatus.resolved), refused(403));
    final today = '${DateTime.now()}'.split(' ').first;
    final who = 'ann (ann@example.org), registered on $today';
    await run(['role', 'ANN@example.org', 'moderator'], 0, '$who, is now: moderator');
    await ann.setStatus(reportId('1'), ReportStatus.resolved);
    await run(['role', 'ann@example.org', 'user'], 0, contains('is now: user'));
    await expectLater(ann.setStatus(reportId('1'), ReportStatus.pending), refused(403));

    // The name may not tell the terminal what to do.
    await ann.rename('ann\u001B[2K');
    final said = await run(['reset-password', 'ann@example.org'], 0, contains('ann?[2K ('));
    // On a line of its own, or what comes after it would be taken for a part of it.
    final password = said.split('\n')[2].trim();
    expect(password, matches(RegExp(r'^[\w-]{12}$')));
    await expectLater(ann.me(), refused(401));
    await expectLater(
      server.login(email: 'ann@example.org', password: 'password of ann'),
      refused(403),
    );
    await server.login(email: 'ann@example.org', password: password);
  });

  test('remove first says who that is, and then leaves nothing of them', () async {
    final (_, server) = await serve();
    final [ann, bob, eve] = [
      for (final name in ['ann', 'bob', 'eve']) await join(server, name),
    ];
    await eve.setAvatar(jpeg);
    await eve.send(pothole('of-eve', photo: jpeg));
    await ann.addComment(reportId('of-eve'), 'Is this true?');
    await ann.send(pothole('of-ann'));
    // They registered a while ago, or they couldn't vote yet.
    final before = openDatabase(data)
      ..execute('UPDATE users SET created_at = created_at - 90000000');
    addTearDown(before.close);
    for (final user in [bob, eve]) {
      await user.vote(reportId('of-ann'), on: true);
      await user.addComment(reportId('of-ann'), 'By the way');
    }
    await eve.addComment(reportId('of-ann'), 'Buy my watches');

    await run(
      ['remove', 'eve@example.org'],
      1,
      allOf(
        startsWith('This is eve (eve@example.org), registered on 20'),
        contains('Reports: 1, comments: 2.\nWith --yes'),
      ),
    );
    await eve.me();
    await run(['remove', 'EVE@example.org', '--yes'], 0, startsWith('Removed eve ('));

    await expectLater(eve.me(), refused(401));
    await expectLater(ann.report(reportId('of-eve')), refused(404));
    final left = await ann.report(reportId('of-ann'));
    expect((left.votes, left.comments), (1, 1));
    expect((await ann.comments(left.id)).items.single.author.name, 'bob');
    expect((await ann.notices()).unread, 1);
    await run(['remove', 'eve@example.org', '--yes'], 1, contains('Nobody has registered'));
    final db = openDatabase(data);
    for (final (table, count) in [
      ...[('users', 2), ('sessions', 2), ('reports', 1), ('votes', 1), ('comments', 1)],
      ...[('notices', 1), ('photos', 0)],
    ]) {
      expect(db.first('SELECT count(*) AS n FROM $table')!['n'], count, reason: table);
    }
    db.close();
  });

  test('nobody else can read the database and its backups', () async {
    final (_, server) = await serve();
    await join(server, 'ann');
    await run(['backup', '$data.copy'], 0, contains('Copied'));
    for (final path in [data, '$data-wal', '$data.copy']) {
      expect(FileStat.statSync(path).modeString(), 'rw-------', reason: path);
    }
    // One that is there already stays as whoever runs the server wants it.
    await Process.run('chmod', ['640', '$data.copy']);
    await run(['role', 'ann@example.org', 'admin'], 0, contains('admin'), file: '$data.copy');
    expect(FileStat.statSync('$data.copy').modeString(), 'rw-r-----');
    // It goes on without the program that does this.
    final nothing = {'PATH': folder.path};
    await run(['sample'], 0, contains('Log in'), file: '$data.other', environment: nothing);
  });

  test('a backup is made while people report, and can be started from', () async {
    final (_, server) = await serve();
    final ann = await join(server, 'ann');
    await ann.send(pothole('first', photo: jpeg));
    var going = true;
    var sent = 1;
    final reporting = () async {
      for (; going && sent < 190; sent++) {
        await ann.send(pothole('$sent', photo: jpeg));
      }
    }();
    final copy = '$data.copy';
    await run(['backup', copy], 0, 'Copied to $copy');
    going = false;
    await reporting;
    expect((await ann.stats()).total, sent);
    await run(['backup', copy], 1, '$copy is there already.');

    final (_, restored) = await serve(file: copy);
    await restored.login(email: 'ann@example.org', password: 'password of ann');
    final report = await restored.report(reportId('first'));
    final http = HttpClient();
    final photo = await (await http.getUrl(restored.photoUrl(report.photo!))).close();
    expect(await photo.expand((bytes) => bytes).toList(), jpeg);
    http.close();
    expect((await restored.stats()).total, lessThanOrEqualTo(sent));
  });

  test('a backup takes nothing away, and one that fails leaves nothing', () async {
    await run(['sample'], 0, contains('Log in'));
    final copy = '$data.copy', part = File('$data.copy.part')..writeAsStringSync('A letter');
    await run(['backup', copy], 1, startsWith('${part.path} is there already.'));
    expect(part.readAsStringSync(), 'A letter');
    part.deleteSync();
    // As if the disk was full: no file may get as large as this copy.
    final result = await Process.run('sh', [
      ...['-c', r'''trap "" XFSZ; ulimit -f 100; exec "$@"''', 'sh'],
      ...[program, '--data', data, 'backup', copy],
    ]);
    expect(result.exitCode, 1);
    expect(result.stderr, startsWith('No copy at $copy: '));
    expect(part.existsSync() || File(copy).existsSync(), isFalse);
    expect(File('${part.path}-journal').existsSync(), isFalse);
    await run(['backup', copy], 0, 'Copied to $copy');
  });

  test('serve makes a backup by itself, and goes on without one', () async {
    await run(['sample'], 0, contains('Log in'));
    final backups = Directory('$data.backups')..createSync();
    final today = '${backups.path}/cityfix-${'${DateTime.now()}'.split(' ').first}.db';
    final (_, server) = await serve(options: ['--backups', backups.path]);
    while (!File(today).existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(backups.listSync(), hasLength(1));
    expect(FileStat.statSync(today).modeString(), 'rw-------');
    Object? reportsIn(String file) {
      final db = openDatabase(file);
      final number = db.first('SELECT count(*) AS n FROM reports')!['n'];
      db.close();
      return number;
    }

    expect(reportsIn(today), allOf(isPositive, reportsIn(data)));
    await join(server, 'ann');

    final (_, other) = await serve(options: ['--backups', '${folder.path}/no']);
    while (!'$errors'.contains('hour')) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect('$errors', contains('failed: There is no folder ${folder.path}/no.'));
    errors.clear();
    await other.login(email: 'ann@example.org', password: 'password of ann');
  });

  test(
    'a server that dies while it makes a backup leaves none, and the next one makes it',
    () async {
      // So much that it takes a moment.
      openDatabase(data)
        ..execute("INSERT INTO photos VALUES ('large', 'image/jpeg', zeroblob(20000000))")
        ..close();
      final backups = Directory('$data.backups')..createSync();
      final today = '${backups.path}/cityfix-${'${DateTime.now()}'.split(' ').first}.db';
      final part = File('$today.part');
      final (process, _) = await serve(options: ['--backups', backups.path]);
      while (!part.existsSync() || part.lengthSync() == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      process.kill(ProcessSignal.sigkill);
      await process.exitCode;
      expect(part.existsSync(), isTrue);
      expect(File(today).existsSync(), isFalse);

      part.setLastModifiedSync(DateTime.now().subtract(const Duration(hours: 2)));
      await serve(options: ['--backups', backups.path]);
      while (!File(today).existsSync()) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(backups.listSync().single.path, today);
    },
  );

  test('stops when it is told to, once it has answered', () async {
    final (process, server) = await serve();
    // This takes a moment, because of the password.
    final joining = join(server, 'ann');
    await Future<void>.delayed(const Duration(milliseconds: 150));
    process.kill();
    final ann = await joining;
    await expectLater(ann.me(), throwsA(isA<OfflineException>()));
    expect(await process.exitCode, 0);
    // Everything is in the one file.
    expect(File('$data-wal').existsSync(), isFalse);
    final (again, client) = await serve();
    await client.login(email: 'ann@example.org', password: 'password of ann');
    again.kill(ProcessSignal.sigint);
    expect(await again.exitCode, 0);
  });

  test('sample fills an empty database, and only that', () async {
    final said = await run(['sample'], 0, startsWith('Log in with'));
    final password = RegExp(r'password (\S+)').firstMatch(said)![1]!;
    final emails = RegExp(r'\S+@example\.org').allMatches(said).map((m) => m[0]!).toList();
    expect(emails, hasLength(9));
    expect(said, matches(RegExp('jason@example.org +suspended')));
    await run(['sample'], 1, contains('needs an empty one'));
    final (_, server) = await serve();
    final admin = await server.login(email: emails.first, password: password);
    expect(admin.role, Role.admin);
    expect((await server.stats()).total, 61);
    await expectLater(
      server.login(email: emails.last, password: password),
      refused(403, message: contains('suspended')),
    );
  });

  test('the area and the contact come from options or settings', () async {
    const options = ['--area', '-33.9, 151,-33.7,151.3', '--contact', ' help@example.org '];
    final (_, server) = await serve(options: options);
    final about = await server.about();
    expect(about.contact, 'help@example.org');
    expect(about.area!.toJson(), {'south': -33.9, 'west': 151, 'north': -33.7, 'east': 151.3});
    final ann = await join(server, 'ann');
    await expectLater(ann.send(pothole('1')), refused(400, field: 'place'));

    const settings = {'CITYFIX_AREA': '-20,170,0,-170', 'CITYFIX_CONTACT': 'Room 12'};
    final (_, fiji) = await serve(file: '$data.2', environment: settings);
    expect((await fiji.about()).contact, 'Room 12');
    expect((await fiji.about()).area!.contains(-17, -179), isTrue);
    final (_, blank) = await serve(file: '$data.3', environment: {'CITYFIX_CONTACT': ''});
    expect((await blank.about()).contact, isNull);
    for (final wrong in [
      ...['', 'Kuala Lumpur', '1,2,3', '1,2,3,4,5', '1,2,x,4', '2,101,NaN,102'],
      // North is below south, no width, and off the map.
      ...['3,101,2,102', '3,101,3,102', '2,101,3,101', '-91,101,3,102', '2,101,3,181'],
    ]) {
      await run(['serve', '--area', wrong], 1, contains('is no area. It has to be SOUTH,WEST'));
    }
  });

  test('says what is wrong in plain words', () async {
    final missing = '${folder.path}/no/x.db';
    // Such as from a setting that is not set. SQLite would forget everything at the end.
    for (final command in ['serve', 'sample']) {
      for (final blank in ['', ' ']) {
        await run([command], 1, contains('is blank'), file: blank);
      }
      final result = await Process.run(program, [command], environment: {'CITYFIX_DATA': ''});
      expect(result.exitCode, 1);
      expect(result.stderr, contains('is blank'));
    }
    for (final command in [
      ['role', 'ann@example.org', 'admin'],
      ['reset-password', 'ann@example.org'],
      ['backup', '${folder.path}/copy.db'],
    ]) {
      await run(command, 1, startsWith('There is no file $data.'));
      expect(File(data).existsSync(), isFalse, reason: 'a wrong path makes no new one');
    }
    for (final command in ['serve', 'sample']) {
      await run([command], 1, contains('Is its folder there'), file: missing);
    }

    final text = File('${folder.path}/letter.txt')..writeAsStringSync('A letter.\n' * 100);
    final newer = '${folder.path}/newer.db';
    openDatabase(newer)
      ..userVersion = 99
      ..close();
    for (final command in [
      ['serve'],
      ['sample'],
      ['role', 'ann@example.org', 'admin'],
    ]) {
      await run(command, 1, contains('is not a database'), file: text.path);
      await run(command, 1, contains('Please update this one'), file: newer);
    }

    final taken = await ServerSocket.bind('127.0.0.1', 0);
    final port = ['--port', '${taken.port}', '--host', '127.0.0.1'];
    await run(['serve', ...port], 1, contains('Another program uses port ${taken.port}'));
    await taken.close();
    await run(['serve', '--host', '192.0.2.1'], 1, contains("Can't answer at 192.0.2.1"));
    await run(['serve', '--web', folder.path], 1, contains('There is no app in'));

    // Now that there is a database:
    await run(['role', 'ann@example.org', 'admin'], 1, contains('Nobody has registered'));
    await run(['backup', missing], 1, contains('There is no folder'));
    for (final wrong in [
      ['serve', '--port', 'x'],
      ['serve', '--port', '65536'],
      ['serve', '9090'],
      ['serve', '--backups', ''],
      ['sample', 'please'],
      ['role', 'ann@example.org', 'king'],
      ['role', 'ann@example.org', 'admin', 'please'],
      ['role'],
      ['reset-password'],
      ['reset-password', 'ann@example.org', 'secret'],
      ['remove'],
      ['remove', 'ann@example.org', 'yes'],
      ['backup'],
      ['backup', ''],
      ['dance'],
    ]) {
      await run(wrong, 64, contains('Usage:'));
    }
  });
}
