@Timeout(Duration(minutes: 1))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cityfix_server/cityfix_server.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('over the network', () {
    const idle = Duration(milliseconds: 300);
    const longest = Duration(seconds: 2);
    late Log log;
    late TestServer server;
    late HttpServer network;
    late CityFixClient ann;
    setUp(() async {
      log = Log();
      server = TestServer();
      network = await log.during(
        () => listen(server.handler, 'localhost', 0, idle: idle, longest: longest),
      );
      ann = CityFixClient(Uri.parse('http://localhost:${network.port}'));
      await ann.register(name: 'Ann', email: 'ann@example.org', password: 'password');
    });
    tearDown(() async {
      ann.close();
      await network.close(force: true);
      server.close();
    });

    /// Writes [text] and then nothing more, and gives the answer once the server hangs up.
    Future<(String answer, Duration after)> raw(
      String text, {
      Duration? every,
      bool hangUp = false,
    }) async {
      final watch = Stopwatch()..start();
      final socket = await Socket.connect('localhost', network.port);
      socket.done.ignore();
      socket.write(text);
      final drip = every == null ? null : Timer.periodic(every, (_) => socket.write('a'));
      if (hangUp) {
        await socket.flush();
        socket.destroy();
        return ('', watch.elapsed);
      }
      final answer = BytesBuilder();
      try {
        await socket.forEach(answer.add);
      } on SocketException {
        // That is a way to hang up too.
      }
      drip?.cancel();
      socket.destroy();
      return (latin1.decode(answer.takeBytes()), watch.elapsed);
    }

    test('whoever says nothing is dropped', () async {
      for (final start in ['', 'GET /api/hea', 'GET /api/health HTTP/1.1\r\nhost: x\r\n']) {
        final (answer, after) = await raw(start);
        expect(answer, isEmpty);
        expect(after, lessThan(idle * 4));
      }
    });

    test('so is whoever never comes to an end', () async {
      const drip = Duration(milliseconds: 50);
      const head = 'POST /api/login HTTP/1.1\r\nhost: x\r\n';
      final (headers, after) = await raw('${head}x: ', every: drip);
      expect(headers, isEmpty);
      expect(after, lessThan(idle * 4));
      final (_, late) = await raw('${head}content-length: 60000\r\n\r\n{', every: drip);
      expect(late, greaterThan(idle * 2));
      expect(late, lessThan(longest * 2));
      await ann.me();
    });

    test('nobody can stop the server by hanging up', () async {
      for (var i = 0; i < 20; i++) {
        await raw(
          'PUT /api/me/avatar HTTP/1.1\r\nhost: x\r\ncontent-length: 5000000\r\n'
          'authorization: Bearer ${ann.token}\r\n\r\n{"photo": "',
          hangUp: true,
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await ann.me();
      expect('$log', isEmpty);
    });

    test('broken requests get no more than an error', () async {
      for (final request in [
        'nonsense\r\n\r\n',
        'GET / HTTP/1.1\r\nhost: a b[::\r\n\r\n',
        'GET /api/reports?after=%FF HTTP/1.1\r\nhost: x\r\n\r\n',
        'GET /%FF HTTP/1.1\r\nhost: x\r\n\r\n',
        'CONNECT example.org:443 HTTP/1.1\r\nhost: x\r\n\r\n',
        'POST /api/login HTTP/1.1\r\nhost: x\r\ncontent-length: -5\r\n\r\n',
        'POST /api/login HTTP/1.1\r\nhost: x\r\ntransfer-encoding: chunked\r\n\r\nzz\r\n',
      ]) {
        final (answer, _) = await raw(request);
        expect(answer, anyOf(isEmpty, matches(RegExp('^HTTP/1.1 (400|500) '))), reason: request);
        expect(answer, isNot(contains('dart')));
      }
      expect('$log', contains('Error parsing request'));
      await ann.me();
    });

    test('a refusal waits until all is sent, or nobody would see it', () async {
      final strict = TestServer(oldest: apiVersion);
      final other = await listen(strict.handler, 'localhost', 0);
      addTearDown(() async {
        await other.close(force: true);
        strict.close();
      });
      for (final (port, token, length, status) in [
        (network.port, 'x', 5000000, 401),
        (network.port, ann.token, 9000000, 413),
        // This app says no version, so it is too old for the other server.
        (other.port, 'x', 5000000, 426),
      ]) {
        final socket = await Socket.connect('localhost', port);
        final answer = socket.map(latin1.decode).join();
        socket.write(
          'PUT /api/me/avatar HTTP/1.1\r\nhost: x\r\nconnection: close\r\n'
          'content-length: $length\r\nauthorization: Bearer $token\r\n\r\n',
        );
        for (var i = 0; i < 5; i++) {
          socket.add(Uint8List(length ~/ 5));
          await socket.flush();
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(await answer, startsWith('HTTP/1.1 $status '));
        socket.destroy();
      }
    });

    test('an answer does not say what the server is made of', () async {
      final http = HttpClient();
      final answer = await (await http.get('localhost', network.port, '/api/health')).close();
      expect(await answer.transform(utf8.decoder).join(), '{"ok":true}');
      expect(answer.headers['x-powered-by'], isNull);
      expect(answer.headers['server'], isNull);
      expect(answer.headers['x-frame-options'], ['DENY']);
      http.close();
    });
  });

  test('a large photo comes through, and a refusal of it comes back', () async {
    final server = TestServer();
    final network = await listen(server.handler, 'localhost', 0);
    final ann = CityFixClient(Uri.parse('http://localhost:${network.port}'));
    await ann.register(name: 'Ann', email: 'ann@example.org', password: 'password');
    final photo = Uint8List(maxPhotoBytes)..setAll(0, jpeg);
    await ann.setAvatar(photo);
    expect(server.db.select('SELECT length(bytes) AS n FROM photos').single['n'], photo.length);
    await expectLater(ann.setAvatar(Uint8List(maxPhotoBytes * 2)), refused(413));
    ann.token = 'not any more';
    await expectLater(ann.setAvatar(photo), refused(401));
    ann.close();
    await network.close(force: true);
    server.close();
  });

  test('one user can not take all the room for photos', () async {
    final server = TestServer();
    final network = await listen(server.handler, 'localhost', 0);
    final ann = CityFixClient(Uri.parse('http://localhost:${network.port}'));
    final bob = CityFixClient(ann.server);
    for (final (user, name) in [(ann, 'ann'), (bob, 'bob')]) {
      await user.register(name: name, email: '$name@example.org', password: 'password');
    }
    final photo = Uint8List(100000)..setAll(0, jpeg);
    await ann.setAvatar(photo);
    // Uploads that never come to their end.
    final sockets = [for (var i = 0; i < 5; i++) await Socket.connect('localhost', network.port)];
    for (final socket in sockets) {
      socket.write(
        'PUT /api/me/avatar HTTP/1.1\r\nhost: x\r\ncontent-length: 7000000\r\n'
        'authorization: Bearer ${ann.token}\r\n\r\n',
      );
      socket.add(Uint8List(6900000));
      await socket.flush();
    }
    await expectLater(ann.setAvatar(photo), refused(503));
    await ann.rename('Ann Marie');
    await bob.setAvatar(photo);
    for (final socket in sockets) {
      socket.destroy();
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await ann.setAvatar(photo);
    ann.close();
    bob.close();
    await network.close(force: true);
    server.close();
  });

  group('the app for browsers', () {
    late Directory folder;
    late File script;
    late TestServer server;
    setUp(() {
      folder = Directory.systemTemp.createTempSync('cityfix');
      File('${folder.path}/secret.txt').writeAsStringSync('secret');
      Directory('${folder.path}/web/assets').createSync(recursive: true);
      File('${folder.path}/web/index.html').writeAsStringSync('<html>CityFix</html>');
      script = File('${folder.path}/web/main.dart.js')..writeAsStringSync('version 1');
      File('${folder.path}/web/assets/a b.json').writeAsStringSync('{}');
      server = TestServer(web: '${folder.path}/web');
    });
    tearDown(() {
      server.close();
      folder.deleteSync(recursive: true);
    });

    test('is there beside the API', () async {
      final page = await server.ask('GET', '/');
      expect(page.body, '<html>CityFix</html>');
      expect(page.headers['content-type'], startsWith('text/html'));
      expect(page.headers['x-frame-options'], 'DENY');
      expect((await server.ask('GET', '/assets/a%20b.json')).body, '{}');
      expect((await server.ask('GET', '/api/health')).statusCode, 200);
      expect((await server.ask('GET', '/api/nothing')).body, contains('error'));
      final head = await server.ask('HEAD', '/');
      expect((head.statusCode, head.body, head.headers['content-length']), (200, '', '20'));
    });

    test('is not kept after an update, also not after one back to an older version', () async {
      final first = await server.ask('GET', '/main.dart.js');
      expect(first.headers['cache-control'], 'no-cache');
      final tag = {
        'if-none-match': first.headers['etag']!,
        'if-modified-since': first.headers['last-modified']!,
      };
      final same = await server.ask('GET', '/main.dart.js', headers: tag);
      expect((same.statusCode, same.body), (304, ''));
      expect(same.headers['cache-control'], 'no-cache');
      script
        ..writeAsStringSync('version 0')
        ..setLastModifiedSync(DateTime(2020));
      final other = await server.ask('GET', '/main.dart.js', headers: tag);
      expect((other.statusCode, other.body), (200, 'version 0'));
    });

    test('is all that can be read there', () async {
      Link('${folder.path}/web/link.txt').createSync('${folder.path}/secret.txt');
      for (final path in [
        '/../secret.txt',
        '/%2e%2e/secret.txt',
        '/..%2fsecret.txt',
        '/assets/..%2f..%2fsecret.txt',
        '/%2Fetc%2Fpasswd',
        '//etc/passwd',
        '/link.txt',
        '/index.html%00',
        '/assets',
        '/assets/',
        '/reports/1',
      ]) {
        final answer = await server.ask('GET', 'http://cityfix.test$path');
        expect(answer.statusCode, 404, reason: path);
        expect(answer.body, isNot(contains('secret')));
      }
    });

    test('is not needed', () async {
      final bare = TestServer();
      addTearDown(bare.close);
      final answer = await bare.ask('GET', '/');
      expect((answer.statusCode, answer.body), (404, 'CityFix is running. The app talks to it.'));
    });
  });
}
