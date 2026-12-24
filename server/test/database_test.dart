import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:cityfix_server/cityfix_server.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('a file', () {
    late Directory folder;
    late String path;
    setUp(() {
      folder = Directory.systemTemp.createTempSync('cityfix');
      path = '${folder.path}/x.db';
    });
    tearDown(() => folder.deleteSync(recursive: true));

    Matcher problem(String message) =>
        throwsA(isA<Problem>().having((e) => e.message, 'message', contains(message)));

    test('is made, and keeps what is in it', () async {
      final server = TestServer(db: openDatabase(path));
      await server.join('Ann');
      server.close();
      final again = TestServer(db: openDatabase(path));
      final ann = again.client();
      await ann.login(email: 'ann@example.org', password: 'password of Ann');
      again.close();
      expect(folder.listSync(), hasLength(1), reason: 'the log beside it is gone');
    });

    test('is made once, also when many want to at the same moment', () async {
      await Future.wait([
        for (var i = 0; i < 8; i++) Isolate.run(() => openDatabase(path).close()),
      ]);
      final db = openDatabase(path);
      expect(db.userVersion, greaterThan(0));
      expect(db.select('SELECT * FROM users'), isEmpty);
      db.close();
    });

    test('of a newer version, another program or no database at all is left as it is', () {
      openDatabase(path)
        ..userVersion = 99
        ..close();
      final newer = File(path).readAsBytesSync();
      expect(() => openDatabase(path), problem('A newer CityFix'));
      // It can still be copied.
      openAsItIs(path).close();
      expect(File(path).readAsBytesSync(), newer);

      // Many programs count their versions from 1 too.
      for (final version in [0, 1, 7]) {
        final other = File('${folder.path}/other$version.db');
        sqlite3.open(other.path)
          ..execute('CREATE TABLE users (id)')
          ..userVersion = version
          ..close();
        final before = other.readAsBytesSync();
        for (final open in <Database Function(String)>[openDatabase, openAsItIs]) {
          expect(() => open(other.path), problem('belongs to another program'));
          expect(other.readAsBytesSync(), before);
        }
      }

      File('${folder.path}/text').writeAsStringSync('This is a letter.\n' * 100);
      expect(() => openDatabase('${folder.path}/text'), problem('is not a database'));
      expect(File('${folder.path}/text').readAsStringSync(), startsWith('This is a letter.'));
      expect(() => openDatabase('${folder.path}/no/x.db'), problem('Is its folder there'));
      expect(() => openDatabase(folder.path), problem("Can't open"));
    });
  });

  test('a change is done as a whole or not at all', () {
    final db = openDatabase();
    void add(String id) => db.execute("INSERT INTO photos VALUES (?, 'image/png', x'00')", [id]);
    expect(
      () => db.transaction(() {
        add('1');
        add('1');
      }),
      throwsA(isA<SqliteException>()),
    );
    expect(db.select('SELECT * FROM photos'), isEmpty);
    expect(
      () => db.transaction(() {
        add('1');
        // As SQLite does by itself when the disk is full.
        db.execute('ROLLBACK');
        throw const FileSystemException('full');
      }),
      throwsA(isA<FileSystemException>()),
    );
    db.transaction(() => add('1'));
    expect(db.select('SELECT * FROM photos'), hasLength(1));
    db.close();
  });

  test('after anything that people do, the counts are right and nothing is left behind', () async {
    final server = TestServer();
    addTearDown(server.close);
    final random = Random(1);
    final users = [
      for (final name in ['Ann', 'Bob', 'Cem', 'Dee']) await server.join(name),
      await server.join('Mod', role: Role.moderator),
    ];
    T any<T>(List<T> list) => list[random.nextInt(list.length)];
    var refusals = 0;
    for (var i = 0; i < 1500; i++) {
      final user = any(users);
      final id = reportId('${random.nextInt(25)}');
      final comment = random.nextInt(i + 1) ~/ 5;
      try {
        await switch (random.nextInt(11)) {
          0 || 1 => user.send(pothole(id, photo: random.nextBool() ? jpeg : null)),
          2 || 3 => user.vote(id, on: true),
          4 => user.vote(id, on: false),
          5 || 6 => user.addComment(id, 'Comment $i'),
          7 => user.removeComment(comment),
          8 => user.setStatus(id, any(ReportStatus.values)),
          9 => random.nextInt(4) == 0 ? user.removeReport(id) : user.report(id),
          _ => random.nextBool() ? user.setAvatar(jpeg) : user.removeAvatar(),
        };
      } on ApiException catch (error) {
        expect(error.statusCode, anyOf(403, 404, 409));
        refusals++;
      }
      // What the command "remove" does.
      if (i == 1200) server.db.execute("DELETE FROM users WHERE name = 'Dee'");
      if (i == 1200) users.removeAt(3);
    }
    expect(refusals, lessThan(1000));
    final db = server.db;
    for (final table in ['reports', 'votes', 'comments', 'notices', 'photos']) {
      expect(server.count(table), greaterThan(0), reason: table);
    }
    expect(
      db.select('''
        SELECT id FROM reports r
        WHERE votes != (SELECT count(*) FROM votes WHERE report_id = r.id)
          OR comments != (SELECT count(*) FROM comments WHERE report_id = r.id)
      '''),
      isEmpty,
    );
    expect(
      db.select('''
        SELECT id FROM photos WHERE id NOT IN (
          SELECT photo FROM reports WHERE photo IS NOT NULL
          UNION SELECT avatar FROM users WHERE avatar IS NOT NULL
        )
      '''),
      isEmpty,
    );
    expect(db.select('PRAGMA foreign_key_check'), isEmpty);
    expect(db.select('PRAGMA integrity_check').single.values.single, 'ok');
  });

  test('every question uses an index, and every index is used', () async {
    final db = _Listening(openDatabase());
    final server = TestServer(db: db);
    addTearDown(server.close);
    final ann = await server.join('Ann');
    final mod = await server.join('Mod', role: Role.moderator);
    for (var i = 0; i < 25; i++) {
      await ann.send(pothole('$i', photo: jpeg));
    }
    for (final user in [ann, mod]) {
      for (final sort in ReportSort.values) {
        for (final mine in [false, true]) {
          for (final status in [null, ...ReportStatus.values]) {
            final page = await user.reports(status: status, sort: sort, mine: mine);
            await user.reports(status: status, sort: sort, mine: mine, after: page.next ?? '1.1.1');
          }
        }
      }
    }
    final comment = await mod.addComment(reportId('1'), 'Hello');
    await mod.comments(reportId('1'));
    await mod.removeComment(comment.id);
    await mod.setStatus(reportId('1'), ReportStatus.resolved);
    await ann.vote(reportId('1'), on: true);
    await ann.vote(reportId('1'), on: false);
    await ann.readNotices((await ann.notices()).notices.first.id);
    await ann.pins(south: 3, west: 101, north: 4, east: 102);
    await ann.pins(south: 3, west: 102, north: 4, east: 101);
    await ann.stats();
    await ann.setAvatar(jpeg);
    await ann.changePassword(current: 'password of Ann', password: 'another password');
    await ann.removeReport(reportId('1'));

    final used = StringBuffer();
    for (final MapEntry(key: sql, value: values) in db.asked.entries) {
      for (final row in db.select('EXPLAIN QUERY PLAN $sql', values)) {
        final step = row['detail'] as String;
        used.writeln(step);
        // The sessions are few, and old ones are looked for only at a login.
        if (step.startsWith('SCAN') && step != 'SCAN sessions') {
          expect(step, contains('INDEX'), reason: sql);
          // Going through all is only for a list of all.
          expect(sql, isNot(matches(RegExp('WHERE r.(user_id|status) = '))), reason: step);
        }
      }
    }
    // SQLite looks for these by itself, when what they refer to is removed.
    const byReference = [
      'users_by_avatar',
      'reports_by_photo',
      'notices_by_report',
      'notices_by_comment',
    ];
    final indexes = db.select("SELECT name FROM sqlite_schema WHERE type = 'index' AND sql != ''");
    for (final name in indexes.map((row) => row['name'] as String)) {
      if (!byReference.contains(name)) expect('$used', contains(name));
    }
  });

  test('the sample has some of everything', () async {
    final server = TestServer();
    addTearDown(server.close);
    final (people, password) = await addSample(server.db, passwords: const Passwords.forTests());
    expect(people, hasLength(8));
    expect(people.map((person) => person.role).toSet(), Role.values.toSet());
    expect(server.count('sessions'), 0);
    final admin = server.client();
    await admin.login(email: people.first.email, password: password);
    final stats = await admin.stats(days: 61);
    expect(stats.total, 60);
    expect(stats.byStatus.values, everyElement(greaterThan(3)));
    expect(stats.days.where((day) => day.count > 0), hasLength(greaterThan(30)));
    for (final table in ['votes', 'comments', 'notices']) {
      expect(server.count(table), greaterThan(30), reason: table);
    }
    expect(server.count('notices WHERE read = 0'), greaterThan(0));
    expect(server.count('photos'), inInclusiveRange(5, 20));
    final late = server.db.select('SELECT max(created_at) AS t FROM notices').single['t'] as int;
    expect(late, lessThanOrEqualTo(DateTime.now().millisecondsSinceEpoch));
    await expectLater(
      addSample(server.db),
      throwsA(isA<Problem>().having((e) => e.message, 'message', contains('empty'))),
    );
  });
}

/// Remembers what the database is asked.
class _Listening implements Database {
  _Listening(this._db);

  final Database _db;
  final asked = <String, List<Object?>>{};

  @override
  ResultSet select(String sql, [List<Object?> parameters = const []]) {
    if (!sql.startsWith('EXPLAIN')) asked[sql] = parameters;
    return _db.select(sql, parameters);
  }

  @override
  void execute(String sql, [List<Object?> parameters = const []]) {
    if (!sql.startsWith(RegExp('BEGIN|COMMIT|ROLLBACK'))) asked[sql] = parameters;
    _db.execute(sql, parameters);
  }

  @override
  bool get autocommit => _db.autocommit;
  @override
  int get lastInsertRowId => _db.lastInsertRowId;
  @override
  void close() => _db.close();
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
