import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:cityfix_server/cityfix_server.dart';
import 'package:cityfix_server/src/database.dart' show versions;
import 'package:cityfix_server/src/reports.dart' show Reports;
import 'package:crypto/crypto.dart';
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

    test('has nothing left in it of a removed account, nor has the log beside it', () async {
      final server = TestServer(db: openDatabase(path));
      final (ann, bob) = (await server.join('Ann'), await server.join('Bob'));
      await ann.send(pothole('of-ann', photo: jpeg));
      await bob.send(pothole('of-bob'));
      bool isThere(String text) => folder.listSync().any(
        (file) => latin1.decode((file as File).readAsBytesSync()).contains(text),
      );
      const hers = ['ann@example.org', 'Pothole of-ann'];
      expect(hers.where(isThere), hers);
      await ann.removeAccount('password of Ann');
      expect(hers.where(isThere), isEmpty);
      expect(isThere('Pothole of-bob'), isTrue);
      // Nor of all that somebody wrote whom an admin has suspended.
      final ada = await server.join('Ada', role: Role.admin);
      await ada.suspend((await bob.me()).id, reason: 'So', removeAll: true);
      expect(isThere('Pothole of-bob'), isFalse);
      server.close();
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

  group('a file of version 1', () {
    late Directory folder;
    late String path;
    setUp(() {
      folder = Directory.systemTemp.createTempSync('cityfix');
      path = '${folder.path}/x.db';
    });
    tearDown(() => folder.deleteSync(recursive: true));

    /// As the first version of the server has left it, with [sql] in it.
    void write(String sql) => sqlite3.open(path)
      ..execute('PRAGMA journal_mode = WAL')
      ..execute('PRAGMA foreign_keys = ON')
      ..execute(versions.first)
      ..userVersion = 1
      ..execute(sql)
      ..close();

    test('gets what is new, and loses nothing', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final (one, two, gone) = (reportId('one'), reportId('two'), reportId('gone'));
      const hash = r'$2a$04$FV2uLCUKqWFxvOjUGjUpYOsZr2FEvjFKtVOYuJUMyVpzSoxdF.6Qe';
      write('''
        INSERT INTO photos VALUES ('photo', 'image/png', x'01'), ('face', 'image/png', x'02');
        INSERT INTO users VALUES
          ('ann', 'Ann', 'ann@example.org', '$hash', 'user', 'face', 1),
          ('bob', 'Bob', 'bob@example.org', '$hash', 'user', NULL, 2),
          ('mod', 'Mod', 'mod@example.org', '$hash', 'moderator', NULL, 3);
        INSERT INTO sessions VALUES
          ('${_digest('of Ann')}', 'ann', $now), ('${_digest('of Mod')}', 'mod', $now);
        INSERT INTO reports (id, user_id, description, latitude, longitude, photo, created_at) VALUES
          ('$one', 'ann', 'Pothole one', 3, 101, 'photo', 10),
          ('$two', 'bob', 'Pothole two', 3, 101, NULL, 20),
          ('$gone', 'bob', 'Gone', 3, 101, NULL, 30);
        INSERT INTO votes VALUES ('$one', 'ann'), ('$one', 'bob'), ('$one', 'mod'), ('$two', 'bob');
        INSERT INTO comments (report_id, user_id, text, created_at) VALUES
          ('$one', 'bob', 'I fell into it', 40), ('$gone', 'ann', 'Where?', 41);
        INSERT INTO notices (user_id, report_id, status, comment_id, created_at, read) VALUES
          ('ann', '$one', NULL, 1, 40, 1),
          ('ann', '$one', 'in_progress', NULL, 50, 1),
          ('ann', '$one', 'resolved', NULL, 60, 0),
          ('bob', '$gone', NULL, 2, 70, 0);
        UPDATE reports SET status = 'resolved', resolved_at = 60 WHERE id = '$one';
        DELETE FROM reports WHERE id = '$gone';
      ''');

      final server = TestServer(db: openDatabase(path));
      final db = server.db;
      expect(db.userVersion, versions.length);
      expect(db.select('PRAGMA foreign_key_check'), isEmpty);
      expect(db.select('PRAGMA foreign_keys').single.values.single, 1);
      expect(db.select('PRAGMA integrity_check').single.values.single, 'ok');

      // They are still logged in.
      final ann = server.client()..token = 'of Ann', mod = server.client()..token = 'of Mod';
      final (:notices, :unread, flagged: _) = await ann.notices();
      expect(unread, 1);
      expect(
        [
          for (final n in notices)
            (n.id, n.kind, n.status, n.commentBy, n.reportId, n.text, n.read),
        ],
        [
          (3, NoticeKind.status, ReportStatus.resolved, null, one, 'Pothole one', false),
          (2, NoticeKind.status, ReportStatus.inProgress, null, one, 'Pothole one', true),
          (1, NoticeKind.comment, null, 'Bob', one, 'Pothole one', true),
        ],
      );
      // What is known of the changes from before. Nobody wrote down who it was.
      final report = await mod.report(one);
      expect(report.changes!.map((c) => (c.status, c.note, c.by, c.at.millisecondsSinceEpoch)), [
        (ReportStatus.inProgress, null, null, 50),
        (ReportStatus.resolved, null, null, 60),
      ]);
      expect(
        (report.comments, report.photo, report.author.avatar),
        (1, '/photos/photo', '/photos/face'),
      );
      // The votes for their own reports are gone.
      expect((report.votes, (await mod.report(two)).votes), (2, 0));

      // The new parts work with the old ones, and no ID comes a second time.
      await mod.setStatus(one, ReportStatus.rejected, note: 'No');
      final last = (await ann.notices()).notices.first;
      expect((last.id, last.note), (5, 'No'));
      await mod.removeReport(one, reason: 'No');
      expect((await ann.notices()).notices.single.kind, NoticeKind.reportRemoved);
      server.close();
      expect(folder.listSync(), hasLength(1));
      // It is done only once.
      openDatabase(path).close();
    });

    test('is as a new one afterwards', () {
      write('');
      Set<Object?> schema(Database db) => {
        for (final row in db.select('SELECT type, name, sql FROM sqlite_schema')) '${row.values}',
      };
      final (old, fresh) = (openDatabase(path), openDatabase());
      expect(schema(old), schema(fresh));
      old.close();
      fresh.close();
    });

    test('stays as it is if that goes wrong half way', () {
      // Such as when the disk is full.
      write('CREATE TABLE blocks (id)');
      expect(() => openDatabase(path), throwsA(isA<Problem>()));
      final db = openAsItIs(path);
      expect(db.userVersion, 1);
      expect(db.select("SELECT 1 FROM sqlite_schema WHERE name = 'changes'"), isEmpty);
      expect(db.select('SELECT comment_id FROM notices'), isEmpty);
      db.close();
    });

    test('has the tables that it always had: there are files with them', () {
      expect(
        _digest(versions.first).substring(0, 16),
        '1106136abb9ff25f',
        reason: 'Never change this version. Add another one.',
      );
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
    final admin = await server.join('Ada', role: Role.admin);
    final ids = [for (final user in users) (await user.me()).id];
    T any<T>(List<T> list) => list[random.nextInt(list.length)];
    var refusals = 0;
    for (var i = 0; i < 1500; i++) {
      final user = any(users);
      final id = reportId('${random.nextInt(25)}');
      final comment = random.nextInt(i + 1) ~/ 5;
      try {
        await switch (random.nextInt(15)) {
          0 || 1 => user.send(pothole(id, photo: random.nextBool() ? jpeg : null)),
          2 || 3 => user.vote(id, on: true),
          4 => user.vote(id, on: false),
          5 || 6 => user.addComment(id, 'Comment $i'),
          7 => user.removeComment(comment, reason: 'So'),
          8 => user.setStatus(id, any(ReportStatus.known), note: 'So'),
          9 => random.nextInt(4) == 0 ? user.removeReport(id, reason: 'So') : user.report(id),
          10 => user.flag(id, reason: any(FlagReason.values), note: 'So'),
          11 => user.flag(id, comment: comment, reason: FlagReason.spam),
          12 => random.nextInt(3) == 0 ? user.dismissFlags(id) : user.reports(),
          13 => random.nextBool() ? user.block(any(ids)) : user.unblock(any(ids)),
          _ => random.nextBool() ? user.setAvatar(jpeg) : user.removeAvatar(),
        };
      } on ApiException catch (error) {
        // Nobody can block themselves, and nobody can flag more than 50 in a day.
        expect(error.statusCode, anyOf(400, 403, 404, 409, 429));
        refusals++;
      }
      if (i == 1200) await users.removeAt(3).removeAccount('password of Dee');
      if (i == 1300) await admin.suspend(ids[2], reason: 'So', removeAll: true);
      if (i == 1300) users.removeAt(2);
      if (i == 1400) await admin.suspend(ids[1], reason: 'So');
      if (i == 1400) users.removeAt(1);
    }
    expect(refusals, lessThan(1200));
    final db = server.db;
    for (final table in [
      ...['reports', 'votes', 'comments', 'notices', 'photos', 'changes', 'flags'],
      ...["notices WHERE kind = 'commentRemoved'", "notices WHERE kind = 'reportRemoved'"],
    ]) {
      expect(server.count(table), greaterThan(0), reason: table);
    }
    expect(server.count("reports WHERE user_id = '${ids[2]}'"), 0);
    expect(server.count("reports WHERE user_id = '${ids[1]}'"), greaterThan(0));
    for (final table in ['votes', 'flags', 'sessions']) {
      expect(server.count("$table WHERE user_id IN ('${ids[1]}', '${ids[2]}')"), 0);
    }
    // Only this kind is left without a report.
    expect(server.count("notices WHERE report_id IS NULL AND kind IN ('status', 'comment')"), 0);
    // Whoever has blocked somebody sees as many comments as they are told that there are.
    await users.first.block(ids[1]);
    for (final report in (await users.first.reports()).items) {
      expect(report.author.id, isNot(ids[1]));
      if (report.comments > Reports.pageLength) continue;
      expect((await users.first.comments(report.id)).items, hasLength(report.comments));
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
    final bob = await server.join('Bob');
    final mod = await server.join('Mod', role: Role.moderator);
    final ada = await server.join('Ada', role: Role.admin);
    for (var i = 0; i < 25; i++) {
      await ann.send(pothole('$i', photo: jpeg));
    }
    for (final user in [ann, mod]) {
      for (final sort in ReportSort.values) {
        for (final mine in [false, true]) {
          for (final status in [null, ...ReportStatus.known]) {
            final page = await user.reports(status: status, sort: sort, mine: mine);
            await user.reports(status: status, sort: sort, mine: mine, after: page.next ?? '1.1.1');
          }
        }
      }
    }
    final comment = await mod.addComment(reportId('1'), 'Hello');
    await mod.comments(reportId('1'));
    await bob.flag(reportId('1'), comment: comment.id, reason: FlagReason.spam);
    await bob.flag(reportId('1'), reason: FlagReason.spam);
    await mod.flagged();
    await mod.notices();
    await mod.dismissFlags(reportId('1'));
    await mod.removeComment(comment.id);
    await mod.setStatus(reportId('1'), ReportStatus.resolved);
    await bob.vote(reportId('1'), on: true);
    await bob.vote(reportId('1'), on: false);
    final bobId = (await bob.me()).id;
    await ann.block(bobId);
    await ann.blocked();
    await ann.unblock(bobId);
    await ada.suspend(bobId, reason: 'So', removeAll: true);
    await ada.suspended();
    await ada.unsuspend(bobId);
    await ann.readNotices((await ann.notices()).notices.first.id);
    await ann.pins(south: 3, west: 101, north: 4, east: 102);
    await ann.pins(south: 3, west: 102, north: 4, east: 101);
    await ann.pins(south: 3, west: 101, north: 4, east: 102, status: ReportStatus.open);
    await ann.stats();
    await ann.setAvatar(jpeg);
    await ann.changePassword(current: 'password of Ann', password: 'another password');
    await ann.removeReport(reportId('1'));

    final used = StringBuffer();
    for (final MapEntry(key: sql, value: values) in db.asked.entries) {
      final steps = [
        for (final row in db.select('EXPLAIN QUERY PLAN $sql', values)) row['detail'] as String,
      ];
      for (final step in steps) {
        used.writeln(step);
        // This goes through what another step has found.
        if (steps.contains(step.replaceFirst('SCAN', 'CO-ROUTINE')) && step.startsWith('SCAN')) {
          continue;
        }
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
      'changes_by_user',
      'blocks_by_blocked',
      'flags_by_comment',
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
    expect(people, hasLength(9));
    expect(people.map((person) => person.account.role).toSet(), Role.values.toSet());
    expect(server.count('sessions'), 0);
    final admin = server.client();
    await admin.login(email: people.first.account.email, password: password);
    final stats = await admin.stats(days: 61);
    expect(stats.total, 61);
    expect(stats.byStatus.values, everyElement(greaterThan(3)));
    expect(stats.days.where((day) => day.count > 0), hasLength(greaterThan(30)));
    for (final table in ['votes', 'comments', 'notices']) {
      expect(server.count(table), greaterThan(30), reason: table);
    }
    expect(server.count('notices WHERE read = 0'), greaterThan(0));
    final PersonDetails(:account, :suspended, :reports, :comments) = people.last;
    expect((account.name, reports, comments), ('Jason', 1, 1));
    expect((await admin.suspended()).single.suspended, suspended);
    await expectLater(
      server.client().login(email: account.email, password: password),
      refused(403, message: contains('You advertise')),
    );
    final [comment, report] = (await admin.flagged()).items;
    expect((comment.comment?.author.name, report.comment), ('Jason', null));
    expect(report.reasons, {FlagReason.spam: 2, FlagReason.wrong: 1});
    expect(report.notes, hasLength(1));
    expect((await admin.notices()).flagged, 2);
    expect(server.count("changes WHERE status = 'rejected' AND note IS NULL"), 0);
    for (final status in ['rejected', 'in_progress', 'resolved']) {
      expect(server.count("changes WHERE status = '$status' AND note IS NOT NULL"), greaterThan(1));
    }
    // They can vote, but have not done so for their own.
    final user = server.client();
    await user.login(email: people[3].account.email, password: password);
    final other = (await user.reports()).items.firstWhere((r) => !r.voted && !r.mine);
    await user.vote(other.id, on: true);
    expect(
      server.count('votes v JOIN reports r ON r.id = v.report_id AND r.user_id = v.user_id'),
      0,
    );
    expect(server.count('photos'), inInclusiveRange(5, 20));
    final late = server.db.select('SELECT max(created_at) AS t FROM notices').single['t'] as int;
    expect(late, lessThanOrEqualTo(DateTime.now().millisecondsSinceEpoch));
    await expectLater(
      addSample(server.db),
      throwsA(isA<Problem>().having((e) => e.message, 'message', contains('empty'))),
    );
  });
}

/// How the server keeps a token.
String _digest(String token) => sha256.convert(utf8.encode(token)).toString();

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
