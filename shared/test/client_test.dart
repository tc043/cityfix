import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  final requests = <http.Request>[];
  setUp(requests.clear);

  CityFixClient client(
    FutureOr<http.Response> Function(http.Request request) answer, {
    String server = 'https://city.example.org',
  }) => CityFixClient(
    Uri.parse(server),
    client: MockClient((request) async {
      requests.add(request);
      return answer(request);
    }),
  )..token = 'secret';

  http.Response json(Object? body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);

  const account = {
    'id': 'a',
    'name': 'Ann',
    'avatar': null,
    'email': 'ann@example.org',
    'role': 'user',
    'createdAt': '2026-05-20T12:00:00.000Z',
  };

  final offline = throwsA(isA<OfflineException>());

  group('a request', () {
    test('says who the user is and what they want', () async {
      final user = client((_) => json({'reports': <Object>[], 'next': null}));
      await user.reports(
        status: ReportStatus.inProgress,
        sort: ReportSort.votes,
        mine: true,
        after: '1.2.a&b',
      );
      final request = requests.single;
      expect(request.method, 'GET');
      expect(request.headers['authorization'], 'Bearer secret');
      expect(request.url.host, 'city.example.org');
      expect(request.url.path, '/api/reports');
      expect(request.url.queryParameters, {
        'status': 'in_progress',
        'sort': 'votes',
        'mine': '1',
        'after': '1.2.a&b',
      });
    });

    test('carries every letter, and no user if there is none', () async {
      final user = client((_) => json({'token': 'new', 'account': account}))..token = null;
      final entered = await user.register(
        name: 'Zoë 🕳️',
        email: 'ann@example.org',
        password: 'pässword',
      );
      expect(requests.single.headers, isNot(contains('authorization')));
      expect(jsonDecode(utf8.decode(requests.single.bodyBytes)), {
        'name': 'Zoë 🕳️',
        'email': 'ann@example.org',
        'password': 'pässword',
      });
      expect((entered.name, user.token), ('Ann', 'new'));
    });

    test('for a photo finds it on the server, wherever the client was', () {
      expect(
        '${client((_) => json({}), server: 'http://localhost:8080').photoUrl('/photos/x')}',
        'http://localhost:8080/photos/x',
      );
    });
  });

  group('a refusal', () {
    test('has the words and the field of the server', () async {
      final user = client((_) => json({'error': 'Zu kurz ü', 'field': 'name'}, 400));
      await expectLater(
        user.rename('x'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'status', 400)
              .having((e) => '$e', 'words', 'Zu kurz ü')
              .having((e) => e.field, 'field', 'name')
              .having((e) => e.isLoggedOut, 'isLoggedOut', isFalse),
        ),
      );
    });

    test('of the token tells the app, unless there is a new one by then', () async {
      var loggedOut = 0;
      late CityFixClient user;
      user = client((request) {
        if (request.url.path == '/api/me') user.token = 'a newer one';
        return json({'error': 'Please log in again'}, 401);
      })..onLoggedOut = () => loggedOut++;
      final refused = throwsA(isA<ApiException>().having((e) => e.isLoggedOut, '', isTrue));
      await expectLater(user.me(), refused);
      expect(loggedOut, 0);
      await expectLater(user.notices(), refused);
      expect(loggedOut, 1);
      user.token = null;
      await expectLater(user.notices(), refused);
      expect(loggedOut, 1);
    });
  });

  group('there is no server', () {
    test('without a network or with a wrong address', () async {
      for (final error in <Object>[
        const SocketException('No route'),
        http.ClientException('Closed'),
        const HandshakeException(),
        ArgumentError('No host specified in URI'),
      ]) {
        // ignore: only_throw_errors
        await expectLater(client((_) => throw error).me(), offline);
      }
      final real = CityFixClient(Uri.parse('nonsense'));
      await expectLater(real.me(), offline);
      real.close();
    });

    test('when something else answers', () async {
      for (final answer in [
        http.Response('<html>Welcome to our Wi-Fi</html>', 200),
        http.Response('<html>Bad Gateway</html>', 502),
        http.Response('', 200),
        http.Response('', 502),
        http.Response('', 302, headers: {'location': 'https://login.example.org'}),
        http.Response('{}', 302, headers: {'location': 'https://login.example.org'}),
        http.Response.bytes([0xFF, 0xFE], 200),
        http.Response('null', 200),
        http.Response('[]', 200),
        http.Response('{"error": 5}', 500),
        http.Response('{"message": "Not here"}', 404),
      ]) {
        final user = client((_) => answer);
        for (final ask in <Future<Object?> Function()>[
          user.me,
          user.logout,
          user.stats,
          user.notices,
          () => user.login(email: 'a@b.org', password: 'x'),
          () => user.report('r'),
          () => user.removeReport('r'),
          () => user.comments('r'),
          () => user.pins(south: 1, west: 1, north: 2, east: 2),
          () => user.changePassword(current: 'x', password: 'y'),
        ]) {
          await expectLater(ask(), offline, reason: '${answer.statusCode} ${answer.body}');
        }
        // Nothing was removed or logged out, so the user still is who they were.
        expect(user.token, 'secret');
      }
    });

    test('when an answer lacks what it should have', () async {
      final user = client((_) => json(<String, Object?>{}));
      await expectLater(user.login(email: 'a@b.org', password: 'x'), offline);
      await expectLater(user.me(), offline);
      expect(user.token, 'secret');
    });
  });

  test('a request ends in time, and stops what it was sending', () async {
    final sockets = <Socket>[];
    final silent = await ServerSocket.bind('localhost', 0);
    final hungUp = Completer<void>();
    silent.listen((socket) {
      sockets.add(socket);
      socket.listen((_) {}, onDone: hungUp.complete, onError: (_) {});
    });
    addTearDown(() async {
      for (final socket in sockets) {
        socket.destroy();
      }
      await silent.close();
    });
    final user = CityFixClient(
      Uri.parse('http://localhost:${silent.port}'),
      timeout: const Duration(milliseconds: 200),
    );
    addTearDown(user.close);
    final watch = Stopwatch()..start();
    await expectLater(
      user.me(),
      throwsA(isA<OfflineException>().having((e) => e.cause, 'cause', isA<TimeoutException>())),
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    await hungUp.future.timeout(const Duration(seconds: 2));
  });

  group('a version that does not fit', () {
    http.Response from(int version, Object? body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {apiHeader: '$version'},
    );

    test('is not taken for no network', () async {
      for (final (version, appIsOlder) in [(apiVersion + 1, true), (apiVersion - 1, false)]) {
        await expectLater(
          client((_) => from(version, {'account': 'all new'})).me(),
          throwsA(isA<MismatchException>().having((e) => e.appIsOlder, 'older', appIsOlder)),
        );
      }
    });

    test('is the first one of the server, which says no number', () async {
      http.Response old(_) => json({'account': 'all new'});
      await expectLater(
        client(old).me(),
        throwsA(isA<MismatchException>().having((e) => e.appIsOlder, 'older', isFalse)),
      );
      // Without a login, it may be any address. The others are a proxy without its server, and what
      // is no answer to this at all.
      await expectLater((client(old)..token = null).me(), offline);
      await expectLater(client((_) => json({'message': 'Bad gateway'}, 502)).me(), offline);
      await expectLater(client((_) => json(['all new'])).me(), offline);
      await expectLater(client((_) => http.Response('<html>Welcome</html>', 200)).me(), offline);
    });

    test('is one that does not know the request, but not one where a report is gone', () async {
      http.Response gone(String message) => http.Response(jsonEncode({'error': message}), 404);
      await expectLater(
        client((_) => gone('There is nothing here')).about(),
        throwsA(isA<MismatchException>().having((e) => e.appIsOlder, 'older', isFalse)),
      );
      await expectLater(
        client((_) => gone('This report is no longer there')).report('id'),
        throwsA(isA<ApiException>()),
      );
    });

    test('is said with every request, and so is the language', () async {
      final user = client((_) => from(apiVersion, account))..language = 'ms';
      await user.me();
      expect(requests.single.headers[apiHeader], '$apiVersion');
      expect(requests.single.headers['accept-language'], 'ms');
    });
  });
}
