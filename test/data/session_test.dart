import 'dart:async';
import 'dart:convert';

import 'package:cityfix/data/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../support/harness.dart';
import '../support/network.dart';

/// A phone that has no room for anything.
class FullPreferences extends Fake implements SharedPreferences {
  @override
  Object? get(String key) => null;
  @override
  Future<bool> setString(String key, String value) async => throw StateError('Full');
  @override
  Future<bool> remove(String key) async => throw StateError('Full');
  @override
  Future<void> reload() async {}
}

void main() {
  late TestServer server;
  late Network network;

  setUp(() {
    server = TestServer();
    addTearDown(server.close);
    addTearDown(pumpEventQueue);
    network = Network(server.httpClient);
    SharedPreferences.setMockInitialValues({'server': '${TestServer.address}'});
  });

  /// Opens the app again, some time after what happened before.
  Future<Session> open() async {
    await pumpEventQueue();
    final session = Session(await SharedPreferences.getInstance(), httpClient: network);
    addTearDown(session.dispose);
    return session;
  }

  Future<void> login(Session session, String name) =>
      session.login(email: '${name.toLowerCase()}@example.org', password: 'password of $name');

  /// How many are logged in on the server.
  int sessions(TestServer server) =>
      server.db.select('SELECT count(*) AS n FROM sessions').first['n'] as int;

  test('opens with preferences that are broken or old', () async {
    final account = jsonEncode((await (await server.join('Ann')).me()).toJson());
    for (final saved in <Map<String, Object>>[
      {'token': 'x'},
      {'token': 5, 'account': account},
      {'token': 'x', 'account': ''},
      {'token': 'x', 'account': '{"id": "1"'},
      {'token': 'x', 'account': '[]'},
      {'token': 'x', 'account': 'null'},
      {'token': 'x', 'account': '{"id": 1}'},
      {'token': 'x', 'account': account.replaceFirst('"user"', '5')},
      {'token': 'x', 'account': true},
      {'account': account},
    ]) {
      SharedPreferences.setMockInitialValues(saved);
      final session = await open();
      expect(session.account, isNull, reason: '$saved');
      expect(session.client.token, isNull, reason: '$saved');
    }
    for (final address in <Object>['', '::', 'city.org', 'ftp://city.org', 'http://', 5]) {
      SharedPreferences.setMockInitialValues({'server': address});
      expect((await open()).server, Session.defaultServer, reason: '$address');
    }
  });

  test('the server answers everyone in the language of the app', () async {
    await server.join('Ann');
    final session = await open()
      ..language = 'ms';
    Matcher says(String text) =>
        throwsA(isA<ApiException>().having((error) => error.message, 'message', text));

    await expectLater(
      session.login(email: 'ann@example.org', password: 'x'),
      says('E-mel atau kata laluan salah'),
    );
    final answer = Completer<void>();
    network.before = (_) async {
      await answer.future;
      return null;
    };
    final entering = login(session, 'Ann');
    // The user chooses another one while the server takes its time.
    session.language = 'en';
    answer.complete();
    await entering;
    await expectLater(session.client.rename(''), says('Please enter your name'));
    session.language = 'ms';
    await expectLater(session.client.rename(''), says('Sila masukkan nama anda'));
    await session.logout();
    await expectLater(session.client.me(), says('Sila log masuk semula'));
    await session.changeServer(Uri.parse('http://other.test'));
    expect(session.client.language, 'ms');
  });

  test('stays logged in without a network', () async {
    await server.join('Ann');
    await login(await open(), 'Ann');
    server.offline = true;
    final session = await open();
    await pumpEventQueue();
    expect(session.account!.name, 'Ann');
    server.offline = false;
    expect((await session.client.me()).name, 'Ann');
  });

  test('works on if nothing can be kept', () async {
    await server.join('Ann');
    final session = Session(FullPreferences(), httpClient: network);
    await session.changeServer(TestServer.address);
    await login(session, 'Ann');
    expect(session.account!.name, 'Ann');
    await session.logout();
    expect(session.account, isNull);
  });

  group('a login that ends after the user', () {
    late Session session;
    late Completer<void> answer;
    late Future<void> pending;

    setUp(() async {
      await server.join('Ann');
      await server.join('Bob');
      server.db.execute('DELETE FROM sessions');
      session = await open();
      answer = Completer();
      network.before = (_) async {
        network.before = null;
        await answer.future;
        return null;
      };
      pending = login(session, 'Ann');
      await pumpEventQueue();
    });

    test('changed the server is forgotten, here and there', () async {
      final other = Uri.parse('https://other.test');
      await session.changeServer(other);
      answer.complete();
      await pending;
      await pumpEventQueue();
      expect(session.account, isNull);
      expect(session.server, other);
      expect(session.client.token, isNull);
      expect(sessions(server), 0);
      expect((await open()).account, isNull);
    });

    test('left is forgotten', () async {
      await session.logout();
      answer.complete();
      await pending;
      await pumpEventQueue();
      expect(session.account, isNull);
      expect(sessions(server), 0);
    });

    test('logged in as somebody else changes nothing', () async {
      await login(session, 'Bob');
      answer.complete();
      await pending;
      await pumpEventQueue();
      expect(session.account!.name, 'Bob');
      expect((await session.client.me()).name, 'Bob');
      expect(sessions(server), 1);
      final next = await open();
      expect(next.account!.name, 'Bob');
      expect((await next.client.me()).name, 'Bob');
    });

    test('changed the server says nothing if it fails', () async {
      await session.changeServer(Uri.parse('https://other.test'));
      server.offline = true;
      answer.complete();
      await pending;
    });
  });

  test('says why a login failed', () async {
    final session = await open();
    await expectLater(login(session, 'Ann'), throwsA(isA<ApiException>()));
    server.offline = true;
    await expectLater(login(session, 'Ann'), throwsA(isA<OfflineException>()));
    expect(session.account, isNull);
  });

  test('ends when the server does not know the user any more', () async {
    await server.join('Ann');
    final session = await open();
    await login(session, 'Ann');
    var told = 0;
    session.addListener(() => told++);
    server.db.execute('DELETE FROM sessions');
    network.requests.clear();
    // More than one call finds out at the same time.
    await Future.wait([
      for (var i = 0; i < 3; i++)
        expectLater(
          session.client.reports(),
          throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
        ),
    ]);
    expect(session.account, isNull);
    expect(session.expired, isTrue);
    expect(told, 1);
    expect(network.requests, isNot(contains('POST /api/logout')));
    expect((await open()).account, isNull);

    await login(session, 'Ann');
    expect(session.expired, isFalse);
    await session.logout();
    expect(session.expired, isFalse);
  });

  test(
    'forgets that the account was to be deleted once the server shows that it is there',
    () async {
      await server.join('Ann');
      final session = await open();
      await login(session, 'Ann');
      server.offline = true;
      await expectLater(session.removeAccount('password of Ann'), throwsA(isA<OfflineException>()));
      server.offline = false;
      await session.refresh();
      await pumpEventQueue();
      // Somebody sets the server up again. What waits for it then stays, as for any other user.
      server.db.execute('DELETE FROM users');
      await session.refresh();
      expect(session.expired, isTrue);
      expect(session.removed, isNull);
    },
  );

  test('leaves the login of another tab alone', () async {
    await server.join('Ann');
    await server.join('Bob');
    // Each tab has read the preferences for itself.
    Future<Session> openTab() {
      SharedPreferences.resetStatic();
      return open();
    }

    Future<String?> kept() async => (await openTab()).account?.name;

    final anns = await openTab();
    final bobs = await openTab();
    await login(anns, 'Ann');
    expect(await kept(), 'Ann');
    await login(bobs, 'Bob');
    expect(await kept(), 'Bob');

    anns.accountChanged(await anns.client.rename('Ann Lee'));
    expect(await kept(), 'Bob');
    server.db.execute("DELETE FROM sessions WHERE user_id = ?", [anns.account!.id]);
    await anns.refresh();
    expect(anns.expired, isTrue);
    expect(await kept(), 'Bob');

    // The last login counts, and its end too.
    await login(anns, 'Ann');
    expect(await kept(), 'Ann Lee');
    await anns.logout();
    expect(await kept(), isNull);
  });

  test('does not mix up two users when an answer is late', () async {
    await server.join('Ann');
    await server.join('Bob');
    final session = await open();
    await login(session, 'Ann');
    final answer = Completer<void>();
    network.before = (request) async {
      if (request.url.path == '/api/me') await answer.future;
      return null;
    };
    final anns = session.client;
    final late = anns.me();
    await session.logout();
    await pumpEventQueue();
    await login(session, 'Bob');
    answer.complete();
    // Ann's session is over, and that is no news for Bob.
    await expectLater(late, throwsA(isA<ApiException>()));
    expect(session.account!.name, 'Bob');
    await expectLater(anns.me(), throwsA(isA<ApiException>()));
    expect((await session.client.me()).name, 'Bob');
  });

  test('does not log out the next user when the last one is refused', () async {
    await server.join('Ann');
    await server.join('Bob');
    final session = await open();
    await login(session, 'Ann');
    final answer = Completer<void>();
    network.before = (request) async {
      if (request.url.path == '/api/logout') throw http.ClientException('No network');
      if (request.url.path == '/api/me') await answer.future;
      return null;
    };
    final late = session.client.me();
    await session.logout();
    server.db.execute('DELETE FROM sessions');
    await login(session, 'Bob');
    answer.complete();
    await expectLater(
      late,
      throwsA(isA<ApiException>().having((e) => e.isLoggedOut, 'isLoggedOut', isTrue)),
    );
    expect(session.account!.name, 'Bob');
  });

  test('logs out without a network, and without waiting for one', () async {
    await server.join('Ann');
    final session = await open();
    await login(session, 'Ann');
    network.before = (_) => Completer<Never>().future;
    await session.logout().timeout(const Duration(seconds: 1));
    expect(session.account, isNull);
    expect(session.client.token, isNull);
    network.before = null;
    server.offline = true;
    expect((await open()).account, isNull);
  });

  test('tells the server about a logout', () async {
    final before = sessions(server);
    await server.join('Ann');
    server.db.execute('DELETE FROM sessions');
    final session = await open();
    await login(session, 'Ann');
    await session.logout();
    await pumpEventQueue();
    expect(sessions(server), before);
  });

  test('goes to another server and stays there', () async {
    await server.join('Ann');
    final session = await open();
    await login(session, 'Ann');
    final owner = session.owner;
    final other = TestServer();
    addTearDown(other.close);
    addTearDown(pumpEventQueue);
    await other.join('Ann');
    final address = Uri.parse('https://other.test:8443');
    await session.changeServer(address);
    expect(session.account, isNull);
    network.server = other.httpClient;
    await login(session, 'Ann');
    expect(session.owner, isNot(owner));
    final next = await open();
    expect(next.server, address);
    expect(next.account!.name, 'Ann');
  });

  test('takes only the address of a server', () async {
    await server.join('Ann');
    final session = await open();
    await login(session, 'Ann');
    for (final address in ['ftp://city.org', 'city.org', 'http://', '/api', 'file:///etc']) {
      expect(() => session.changeServer(Uri.parse(address)), throwsArgumentError, reason: address);
    }
    expect(session.account!.name, 'Ann');
    expect(session.server, TestServer.address);
  });

  test('knows the same user on the same server, however its address is written', () async {
    await server.join('Ann');
    final session = await open();
    await login(session, 'Ann');
    final owner = session.owner;
    await session.changeServer(Uri.parse('${TestServer.address}/'));
    await login(session, 'Ann');
    expect(session.owner, owner);
  });

  test('keeps the last of many changes at once', () async {
    await server.join('Ann');
    final session = await open();
    await login(session, 'Ann');
    unawaited(session.logout());
    unawaited(login(session, 'Ann'));
    await session.logout();
    await pumpEventQueue();
    expect(session.account, isNull);
    final kept = await SharedPreferences.getInstance();
    expect(kept.getKeys(), {'server'});
  });

  test('sees that the role changed, but not over a newer change', () async {
    final ann = await server.join('Ann');
    final session = await open();
    await login(session, 'Ann');
    server.db.execute("UPDATE users SET role = 'moderator'");
    await session.refresh();
    expect(session.account!.role, Role.moderator);
    expect((await open()).account!.role, Role.moderator);

    final answer = Completer<void>();
    network.before = (_) async {
      // The answer is from before the new name.
      final old = jsonEncode((await ann.me()).toJson());
      await answer.future;
      return http.Response(old, 200);
    };
    final refresh = session.refresh();
    await pumpEventQueue();
    session.accountChanged(await ann.rename('Ann Lee'));
    answer.complete();
    await refresh;
    expect(session.account!.name, 'Ann Lee');
  });
}
