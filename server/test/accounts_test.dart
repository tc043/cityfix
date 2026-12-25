import 'package:cityfix_server/cityfix_server.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  final clock = Clock();
  late SlowPasswords passwords;
  late TestServer server;
  setUp(() {
    passwords = SlowPasswords();
    server = TestServer(now: clock.call, passwords: passwords, behindProxy: true);
  });
  tearDown(() => server.close());

  Future<int> login(String email, String password, {String from = '10.0.0.1'}) async =>
      (await server.ask(
        'POST',
        '/api/login',
        body: {'email': email, 'password': password},
        headers: {'x-forwarded-for': from},
      )).statusCode;

  group('registering', () {
    test('trims the email and makes the name one line', () async {
      final user = server.client();
      final account = await user.register(
        name: '  Ann\n of  Ampang ',
        email: ' Ann@Example.org ',
        password: 'password of Ann',
      );
      expect(account.name, 'Ann of Ampang');
      expect(account.email, 'Ann@Example.org');
      expect(account.role, Role.user);
      expect(account.createdAt.isAtSameMomentAs(clock.time), isTrue);
      expect((await user.me()).id, account.id);
      await server.client().login(email: 'ANN@example.ORG', password: 'password of Ann');
    });

    test('says which field is wrong', () async {
      Future<void> join(String name, String email, String password) =>
          server.client().register(name: name, email: email, password: password);
      await expectLater(join(' ', 'a@b.org', 'password'), refused(400, field: 'name'));
      await expectLater(join('\u200B', 'a@b.org', 'password'), refused(400, field: 'name'));
      await expectLater(join('Ann', 'a@b', 'password'), refused(400, field: 'email'));
      await expectLater(join('Ann', 'a@b.org', '1234567'), refused(400, field: 'password'));
      await expectLater(join('Ann', 'a@b.org', 'é' * 37), refused(400, field: 'password'));
      expect(server.count('users'), 0);
      await join('Ann', 'a@b.org', 'é' * 36);
    });

    test('the same email twice at the same moment makes one account', () async {
      Future<Object> join() => server
          .client()
          .register(name: 'Ann', email: 'ann@example.org', password: 'password')
          .then<Object>((account) => account, onError: (Object error) => error);
      final results = await Future.wait([join(), join(), join()]);
      expect(results.whereType<Account>(), hasLength(1));
      expect(results.whereType<ApiException>().map((e) => (e.statusCode, e.field)), [
        (409, 'email'),
        (409, 'email'),
      ]);
      expect(server.count('users'), 1);
      expect(server.count('sessions'), 1);
    });

    test('leaves nothing behind when it goes wrong half way', () async {
      server.db.execute('''
        CREATE TRIGGER broken BEFORE INSERT ON sessions BEGIN SELECT RAISE(ABORT, 'no'); END;
      ''');
      final log = await logOf(() => expectLater(server.join('Ann'), refused(500)));
      expect(log, startsWith('POST /api/register: no (1811) in INSERT INTO sessions'));
      expect(log, isNot(contains('ann@example.org')));
      expect(server.count('users'), 0);
    });
  });

  group('logging in', () {
    setUp(() => server.join('Ann'));

    test('does not tell whether there is such a user', () async {
      final answers = [
        for (final email in ['ann@example.org', 'nobody@example.org'])
          await server.ask('POST', '/api/login', body: {'email': email, 'password': 'wrong'}),
      ];
      expect(answers.map((a) => a.statusCode), [403, 403]);
      expect(answers.first.body, answers.last.body);
      // Both are compared with a hash that takes as long.
      expect(passwords.compared, hasLength(2));
      expect(passwords.compared.map((hash) => hash.substring(0, 7)).toSet(), hasLength(1));
      expect(passwords.compared.map((hash) => hash.length).toSet(), hasLength(1));
    });

    test('takes no password longer than bcrypt looks at', () async {
      await server.client().register(name: 'Bob', email: 'bob@example.org', password: 'a' * 72);
      expect(await login('bob@example.org', 'a' * 72), 200);
      expect(await login('bob@example.org', 'a' * 73), 403);
    });

    test('ends ten wrong passwords for this address only, and not for good', () async {
      for (var i = 0; i < 10; i++) {
        expect(await login('ann@example.org', 'wrong $i'), 403);
      }
      expect(await login(' ANN@example.org', 'password of Ann'), 429);
      expect(await login('ann@example.org', 'password of Ann', from: '10.0.0.2'), 200);
      clock.pass(const Duration(minutes: 15));
      expect(await login('ann@example.org', 'password of Ann'), 200);
    });

    test('many can do it from one address, but not try the passwords of many', () async {
      for (var i = 0; i < 150; i++) {
        expect(await login('ann@example.org', 'password of Ann'), 200);
      }
      for (var i = 0; i < 100; i++) {
        expect(await login('user$i@example.org', 'password'), 403);
      }
      expect(await login('user@example.org', 'password'), 429);
      expect(await login('ann@example.org', 'password of Ann', from: '10.0.0.2'), 200);
    });

    test('many tries at the same moment are no way around the limit', () async {
      Future<List<int>> tryMany() =>
          Future.wait([for (var i = 0; i < 30; i++) login('ann@example.org', 'wrong $i')]);
      // Of those that come together, the server looks only at a few.
      final answers = [for (var i = 0; i < 5; i++) ...await tryMany()];
      expect(answers.where((status) => status == 403), hasLength(10));
      expect(await tryMany(), everyElement(429));
    });

    test('from one address is done for four at the same moment, so that others get in', () async {
      final ann = server.client();
      await ann.login(email: 'ann@example.org', password: 'password of Ann');
      Future<int> post(String path, Json body) async => (await server.ask(
        'POST',
        path,
        token: ann.token,
        body: body,
        headers: {'x-forwarded-for': '10.0.0.1'},
      )).statusCode;
      final bob = {'name': 'Bob', 'email': 'bob@example.org', 'password': 'password of Bob'};
      final change = {'current': 'password of Ann', 'password': 'password of Ann'};
      Future<void> whileBusy(int count, Future<void> Function() then) async {
        if (count == 0) return then();
        final going = passwords.during(
          () => login('ann@example.org', 'password of Ann'),
          () => whileBusy(count - 1, then),
        );
        expect(await going, 200);
      }

      await whileBusy(3, () async => expect(await login('ann@example.org', 'wrong'), 403));
      await whileBusy(4, () async {
        for (var i = 0; i < 40; i++) {
          expect(await login('ann@example.org', 'wrong'), 503);
          expect(await post('/api/register', bob), 503);
          expect(await post('/api/me/password', change), 503);
        }
        expect(await login('ann@example.org', 'password of Ann', from: '10.0.0.2'), 200);
      });
      // Those did not count as tries.
      expect(await login('ann@example.org', 'password of Ann'), 200);
      expect(await post('/api/register', bob), 200);
      expect(await post('/api/me/password', change), 200);
    });

    test('an address is what the proxy says, and a customer in IPv6', () async {
      for (var i = 0; i < 10; i++) {
        // Only the last one is from the proxy.
        expect(await login('ann@example.org', 'wrong', from: '10.9.9.$i, 10.0.0.1'), 403);
        expect(await login('ann@example.org', 'wrong', from: '2001:db8:1:$i::$i'), 403);
        expect(await login('ann@example.org', 'wrong', from: '::ffff:10.0.0.3'), 403);
      }
      expect(await login('ann@example.org', 'wrong', from: '10.0.0.1'), 429);
      expect(await login('ann@example.org', 'wrong', from: '2001:db8:1:77::77'), 429);
      expect(await login('ann@example.org', 'wrong', from: '2001:db8:2::'), 403);
      expect(await login('ann@example.org', 'wrong', from: '::ffff:10.0.0.4'), 403);
    });

    test('without a proxy, nobody can make up an address', () async {
      final open = TestServer(now: clock.call);
      addTearDown(open.close);
      Future<int> guess(int i) async => (await open.ask(
        'POST',
        '/api/login',
        body: {'email': 'ann@example.org', 'password': 'wrong'},
        headers: {'x-forwarded-for': '10.0.0.$i'},
      )).statusCode;
      await logOf(() async {
        expect([for (var i = 0; i < 11; i++) await guess(i)].last, 429);
      });
    });

    test('not when the password changes or the account goes meanwhile', () async {
      final id = server.db.select('SELECT id FROM users').first['id'] as String;
      final sessions = server.count('sessions');
      Future<int> enter() => login('ann@example.org', 'password of Ann');
      final reset = await passwords.during(
        enter,
        () => Accounts(server.db, passwords: passwords).setPassword(id, 'another password'),
      );
      expect(reset, 403);
      expect(server.count('sessions'), 0, reason: 'there were $sessions');

      final deleted = await passwords.during(
        () => login('ann@example.org', 'another password'),
        () => server.db.execute('DELETE FROM users'),
      );
      expect(deleted, 403);
      expect(server.count('sessions'), 0);
    });
  });

  test('30 new accounts from one address are enough for a while', () async {
    for (var i = 0; i < 30; i++) {
      await server.join('User$i');
    }
    await expectLater(server.join('Ann'), refused(429));
    clock.pass(const Duration(minutes: 15));
    await server.join('Ann');
  });

  test('100 new accounts from one address are enough for a day', () async {
    for (var i = 0; i < 100; i++) {
      if (i % 30 == 0) clock.pass(const Duration(minutes: 15));
      await server.join('User$i');
    }
    clock.pass(const Duration(minutes: 15));
    await expectLater(server.join('Ann'), refused(429, message: contains('tomorrow')));
    clock.pass(const Duration(days: 1));
    await server.join('Ann');
  });

  group('a session', () {
    test('ends with the logout, and only that one', () async {
      final ann = await server.join('Ann');
      final other = server.client();
      await other.login(email: 'ann@example.org', password: 'password of Ann');
      final token = ann.token;
      await ann.logout();
      expect(ann.token, isNull);
      expect((await server.ask('GET', '/api/me', token: token)).statusCode, 401);
      await other.me();
    });

    test('goes on while it is used, and ends after 90 days without', () async {
      final ann = await server.join('Ann');
      for (var i = 0; i < 3; i++) {
        clock.pass(const Duration(days: 89));
        await ann.me();
      }
      clock.pass(const Duration(days: 90, hours: 1));
      await expectLater(ann.me(), refused(401));
      await server.join('Bob');
      expect(server.count('sessions'), 1);
    });

    test('the one not used for the longest time makes way for the 21st', () async {
      final devices = [await server.join('Ann')];
      for (var i = 0; i < 20; i++) {
        clock.pass(const Duration(hours: 2));
        await devices.first.me();
        devices.add(server.client());
        await devices.last.login(email: 'ann@example.org', password: 'password of Ann');
      }
      expect(server.count('sessions'), Accounts.maxSessions);
      await expectLater(devices[1].me(), refused(401));
      await devices[0].me();
      await devices[2].me();
    });

    test('is not in the database as it is', () async {
      final ann = await server.join('Ann');
      final kept = server.db.select('SELECT token FROM sessions').first['token'];
      expect(kept, isNot(ann.token));
      expect((await server.ask('GET', '/api/me', token: '$kept')).statusCode, 401);
    });
  });

  group('changing the password', () {
    late CityFixClient ann, tablet;
    setUp(() async {
      ann = await server.join('Ann');
      tablet = server.client();
      await tablet.login(email: 'ann@example.org', password: 'password of Ann');
    });

    test('logs out the other devices', () async {
      await ann.changePassword(current: 'password of Ann', password: 'a new password');
      await ann.me();
      await expectLater(tablet.me(), refused(401));
      expect(await login('ann@example.org', 'password of Ann'), 403);
      expect(await login('ann@example.org', 'a new password'), 200);
    });

    test('needs the old one and a good new one', () async {
      Future<void> change(String current, String password) =>
          ann.changePassword(current: current, password: password);
      await expectLater(change('wrong', 'a new password'), refused(400, field: 'current'));
      for (var i = 0; i < 20; i++) {
        // That is no wrong password.
        await expectLater(change('password of Ann', 'short'), refused(400, field: 'password'));
      }
      await tablet.me();
      for (var i = 0; i < 9; i++) {
        await expectLater(change('wrong', 'a new password'), refused(400));
      }
      await expectLater(change('password of Ann', 'a new password'), refused(429));
    });

    test('is not done by a device that is logged out meanwhile', () async {
      final change = passwords.during(
        () => tablet.changePassword(current: 'password of Ann', password: 'of a thief'),
        () => ann.changePassword(current: 'password of Ann', password: 'a new password'),
      );
      await expectLater(change, refused(401));
      expect(await login('ann@example.org', 'of a thief'), 403);
      expect(await login('ann@example.org', 'a new password'), 200);
    });

    test('twice at the same moment on one device does it once', () async {
      final change = passwords.during(
        () => ann.changePassword(current: 'password of Ann', password: 'the first one'),
        () => ann.changePassword(current: 'password of Ann', password: 'the second one'),
      );
      await expectLater(change, refused(400, field: 'current'));
      expect(await login('ann@example.org', 'the second one'), 200);
    });
  });

  group('removing the account', () {
    late CityFixClient ann, bob, mod;
    setUp(() async {
      ann = await server.join('Ann');
      bob = await server.join('Bob');
      mod = await server.join('Mod', role: Role.moderator);
    });

    test('leaves nothing of what the user wrote, and all of the others', () async {
      final (ofAnn, ofBob) = (reportId('ann'), reportId('bob'));
      await ann.setAvatar(jpeg);
      await ann.send(pothole('ann', photo: jpeg, at: clock.time));
      await bob.send(pothole('bob', at: clock.time));
      final (annId, bobId) = ((await ann.me()).id, (await bob.me()).id);
      // Ann, about Bob and what he wrote.
      await ann.vote(ofBob, on: true);
      final comment = await ann.addComment(ofBob, 'I saw this too');
      await ann.flag(ofBob, reason: FlagReason.wrong);
      await ann.block(bobId);
      // The others, about Ann and what she wrote.
      await bob.vote(ofAnn, on: true);
      await mod.removeComment((await bob.addComment(ofAnn, 'Fool')).id, reason: 'Be kind');
      await bob.addComment(ofAnn, 'Sorry');
      await bob.flag(ofAnn, reason: FlagReason.spam);
      await mod.flag(ofBob, comment: comment.id, reason: FlagReason.spam);
      await bob.block(annId);
      await mod.setStatus(ofAnn, ReportStatus.inProgress);
      await mod.setStatus(ofBob, ReportStatus.inProgress, note: 'We are on it');

      expect(await server.client().accountExists(annId), isTrue);
      await ann.removeAccount('password of Ann');
      expect(await server.client().accountExists(annId), isFalse);
      expect(ann.token, isNull);
      expect(await login('ann@example.org', 'password of Ann'), 403);
      final left = await mod.report(ofBob);
      expect((left.votes, left.comments), (0, 0));
      expect((left.changes!.single.by, left.changes!.single.note), ('Mod', 'We are on it'));
      await expectLater(bob.report(ofAnn), refused(404));
      expect(await bob.blocked(), isEmpty);
      // He is still told why his comment went, but not of hers.
      expect((await bob.notices()).notices.map((n) => (n.kind, n.reportId)), [
        (NoticeKind.status, ofBob),
        (NoticeKind.commentRemoved, null),
      ]);
      for (final (table, count) in [
        ...[('users', 2), ('sessions', 2), ('reports', 1), ('votes', 0), ('comments', 0)],
        ...[('notices', 2), ('photos', 0), ('flags', 0), ('blocks', 0), ('changes', 1)],
      ]) {
        expect(server.count(table), count, reason: table);
      }
      // Her address is free again.
      await server.join('Ann');
    });

    test('of staff keeps what they did for others', () async {
      await ann.send(pothole('1', at: clock.time));
      await mod.setStatus(reportId('1'), ReportStatus.rejected, note: 'Not our road');
      await mod.removeAccount('password of Mod');
      final change = (await ann.report(reportId('1'))).changes!.single;
      expect((change.status, change.note), (ReportStatus.rejected, 'Not our road'));
      expect((await ann.notices()).notices.single.note, 'Not our road');
    });

    test('needs the password, and wrong ones count as when changing it', () async {
      for (var i = 0; i < 5; i++) {
        await expectLater(
          ann.removeAccount('wrong'),
          refused(400, field: 'password', message: 'This is not your password'),
        );
        await expectLater(
          ann.changePassword(current: 'wrong', password: 'a new password'),
          refused(400, field: 'current'),
        );
      }
      await expectLater(ann.removeAccount('password of Ann'), refused(429));
      expect((await server.ask('DELETE', '/api/me', token: ann.token)).statusCode, 400);
      await ann.me();
      clock.pass(const Duration(minutes: 15));
      await ann.removeAccount('password of Ann');
      expect(server.count('users'), 2);
    });

    test('is not done if the password changes or the user is logged out meanwhile', () async {
      final tablet = server.client();
      await tablet.login(email: 'ann@example.org', password: 'password of Ann');
      final removal = passwords.during(
        () => tablet.removeAccount('password of Ann'),
        () => ann.changePassword(current: 'password of Ann', password: 'a new password'),
      );
      await expectLater(removal, refused(401));
      final again = passwords.during(
        () => ann.removeAccount('a new password'),
        () => server.db.execute('DELETE FROM sessions'),
      );
      await expectLater(again, refused(401));
      expect(server.count('users'), 3);
    });
  });

  group('the avatar and the name', () {
    test('of an old avatar nothing stays', () async {
      final ann = await server.join('Ann');
      final first = (await ann.setAvatar(jpeg)).avatar;
      final second = (await ann.setAvatar(jpeg)).avatar;
      expect(second, isNot(first));
      expect(server.count('photos'), 1);
      await expectLater(ann.setAvatar([1, 2, 3]), refused(400, field: 'photo'));
      expect((await ann.me()).avatar, second);
      expect((await ann.removeAvatar()).avatar, isNull);
      expect(server.count('photos'), 0);
      await ann.removeAvatar();
    });

    test('a photo does not stay when the rest goes wrong', () async {
      final ann = await server.join('Ann');
      server.db.execute('''
        CREATE TRIGGER broken BEFORE UPDATE OF avatar ON users
        BEGIN SELECT RAISE(ABORT, 'no'); END;
      ''');
      await logOf(() => expectLater(ann.setAvatar(jpeg), refused(500)));
      expect(server.count('photos'), 0);
    });

    test('others see them at once', () async {
      final ann = await server.join('Ann');
      await ann.send(pothole('1'));
      await ann.rename('Ann Marie');
      final avatar = (await ann.setAvatar(jpeg)).avatar;
      final author = (await (await server.join('Bob')).reports()).items.single.author;
      expect((author.name, author.avatar), ('Ann Marie', avatar));
      await expectLater(ann.rename(' '), refused(400, field: 'name'));
    });
  });

  test('nobody can give themselves a role, and a new one counts at once', () async {
    final ann = await server.join('Ann');
    final answer = await server.ask(
      'POST',
      '/api/register',
      body: {'name': 'Eve', 'email': 'eve@example.org', 'password': 'password', 'role': 'admin'},
    );
    expect(answer.body, contains('"role":"user"'));
    await server.ask('PATCH', '/api/me', token: ann.token, body: {'name': 'Ann', 'role': 'admin'});
    expect((await ann.me()).role, Role.user);
    await ann.send(pothole('1'));
    await expectLater(ann.setStatus(reportId('1'), ReportStatus.resolved), refused(403));
    server.db.execute("UPDATE users SET role = 'moderator' WHERE name = 'Ann'");
    await ann.setStatus(reportId('1'), ReportStatus.resolved);
  });
}
