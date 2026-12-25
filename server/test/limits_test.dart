import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cityfix_server/cityfix_server.dart';
import 'package:cityfix_server/src/errors.dart';
import 'package:cityfix_server/src/limiter.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart' show Request;
import 'package:test/test.dart';

import 'support.dart';

void main() {
  final id = reportId('1');
  late Clock clock;
  late TestServer server;
  late CityFixClient ann;
  setUp(() async {
    clock = Clock();
    server = TestServer(now: clock.call);
    ann = await server.join('Ann');
  });
  tearDown(() => server.close());

  Future<(int, Json)> ask(
    String method,
    String path, [
    Object? body,
    Map<String, String> headers = const {},
  ]) async {
    final answer = await server.ask(method, path, token: ann.token, body: body, headers: headers);
    return (answer.statusCode, jsonDecode(answer.body) as Json);
  }

  Json report([Json change = const {}]) => {
    'description': 'Pothole',
    'latitude': 3.1,
    'longitude': 101.6,
    ...change,
  };

  group('a body', () {
    test('that is not a JSON object is refused', () async {
      for (final body in <Object>[
        '',
        'null',
        '[]',
        '"text"',
        '{',
        '{"name": "Ann"',
        '{"name": 1e}',
        '[' * 60000,
        [0xFF, 0xFE],
        [...utf8.encode('{"name": "'), 0xC3, ...utf8.encode('"}')],
      ]) {
        final (status, answer) = await ask('PATCH', '/api/me', body);
        expect(status, 400);
        expect(answer['error'], isNotEmpty);
      }
      expect((await ann.me()).name, 'Ann');
    });

    test('has a largest size, also if it does not say how large it is', () async {
      final name = {'name': 'a' * 65536};
      expect((await ask('PATCH', '/api/me', name)).$1, 413);
      final unknown = http.StreamedRequest('PATCH', TestServer.address.resolve('/api/me'))
        ..headers['authorization'] = 'Bearer ${ann.token}';
      unknown.sink.add(utf8.encode(jsonEncode(name)));
      unawaited(unknown.sink.close());
      expect((await server.httpClient.send(unknown)).statusCode, 413);
      final large = report({'description': 'a' * (8 * 1024 * 1024)});
      expect((await ask('PUT', '/api/reports/$id', large)).$1, 413);
    });

    test('with something of a wrong type is refused, and says what', () async {
      for (final (method, path, body, field) in <(String, String, Json, String?)>[
        ('POST', '/api/register', {'name': 1, 'email': 'a@b.org', 'password': 'password'}, 'name'),
        ('POST', '/api/register', {'name': 'Ann', 'email': 'a@b.org'}, 'password'),
        ('POST', '/api/login', {'email': <Object>[], 'password': 'x'}, 'email'),
        ('POST', '/api/login', {'email': 'a' * 300, 'password': 'x'}, 'email'),
        ('POST', '/api/login', {'email': 'a@b.org', 'password': true}, 'password'),
        ('PATCH', '/api/me', {'name': null}, 'name'),
        ('PUT', '/api/me/avatar', {'photo': 1}, 'photo'),
        ('POST', '/api/me/password', {'current': 'x', 'password': 1}, 'password'),
        ('POST', '/api/notices/read', {'upTo': '1'}, null),
        ('POST', '/api/notices/read', {'upTo': 1.5}, null),
        ('PUT', '/api/reports/$id/status', {'status': 1}, 'status'),
        ('PUT', '/api/reports/$id/status', {'status': 'gone'}, 'status'),
        ('PUT', '/api/reports/$id/status', {'status': 'other'}, 'status'),
        ('PUT', '/api/reports/$id/status', {'status': 'pending', 'note': 1}, 'note'),
        ('DELETE', '/api/reports/$id', {'reason': 1}, 'reason'),
        ('DELETE', '/api/me', {'password': 1}, 'password'),
        ('PUT', '/api/reports/$id', report({'description': 1}), 'description'),
        ('PUT', '/api/reports/$id', report({'description': ' '}), 'description'),
        ('PUT', '/api/reports/$id', report({'latitude': '3.1'}), 'place'),
        ('PUT', '/api/reports/$id', report({'longitude': null}), 'place'),
        ('PUT', '/api/reports/$id', report({'latitude': 90.001}), 'place'),
        ('PUT', '/api/reports/$id', report({'longitude': -180.001}), 'place'),
        ('PUT', '/api/reports/$id', report({'address': 1}), 'address'),
        ('PUT', '/api/reports/$id', report({'waited': 'long'}), 'waited'),
        ('PUT', '/api/reports/$id', report({'photo': <Object>[]}), 'photo'),
      ]) {
        final (status, answer) = await ask(method, path, body);
        expect((status, answer['field']), (400, field), reason: '$path $body');
      }
      for (final number in ['1e999', '-1e999', '12345678901234567890123']) {
        final body = '{"description": "Pothole", "latitude": $number, "longitude": 1}';
        expect((await ask('PUT', '/api/reports/$id', body)).$1, 400);
      }
      expect(server.count('reports'), 0);
    });
  });

  group('a text', () {
    test('may be as long as the counter in the app says', () async {
      const kiss = '👩🏻‍❤️‍💋‍👨🏿';
      expect(kiss.length, 15);
      for (final letter in ['a', 'é', '😀', kiss]) {
        final longest = letter * maxDescriptionLength;
        final (_, sent) = await ask('PUT', '/api/reports/$id', report({'description': longest}));
        expect(sent['description'], longest);
        final comment = letter * maxCommentLength;
        expect((await ann.addComment(id, ' $comment ')).text, comment);
        expect((await ann.rename(letter * maxNameLength)).name, letter * maxNameLength);
        await expectLater(ann.addComment(id, '$comment+'), refused(400, field: 'text'));
        await expectLater(ann.rename('${letter * maxNameLength}+'), refused(400, field: 'name'));
        await ann.removeReport(id);
        final (status, _) = await ask(
          'PUT',
          '/api/reports/$id',
          report({'description': '$longest+'}),
        );
        expect(status, 400);
      }
    });

    test('has an end, whatever a character is made of', () async {
      // Marks over marks: this counts as one character.
      final (status, _) = await ask('PATCH', '/api/me', {'name': 'e${'\u0301' * 1300}'});
      expect(status, 400);
    });

    test('comes back as it was, with whatever is in it', () async {
      const text = 'Zero \u0000 and "quotes"\' ; DROP TABLE users; -- 🕳️ \u202E עברית \\ <b>';
      await ann.send(pothole('1', at: clock.time));
      final comment = await ann.addComment(id, text);
      expect(comment.text, text);
      expect((await ann.comments(id)).items.single.text, text);
      // Half of a pair can't be kept.
      final (status, answer) = await ask('PATCH', '/api/me', r'{"name": "Ann \ud83d"}');
      expect((status, answer['name']), (200, 'Ann \uFFFD'));
    });
  });

  group('an address', () {
    test('that makes no sense is refused', () async {
      for (final (path, status) in [
        ('/api/reports?after=', 400),
        ('/api/reports?after=1', 400),
        ('/api/reports?after=1.2', 400),
        ('/api/reports?after=a.b.c', 400),
        ('/api/reports?after=1.2.3.4', 400),
        ('/api/reports?after=99999999999999999999.1.a', 400),
        ('/api/reports?status=', 400),
        ('/api/reports?status=gone', 400),
        ('/api/reports?after=-1.-1.%00', 200),
        ('/api/reports?after=1.1.%27%20OR%201%3D1--', 200),
        ('/api/reports/$id/comments?after=x', 400),
        ('/api/reports/$id/comments?after=99999999999999999999', 400),
        ('/api/reports/${'a' * 5000}', 404),
        ('/api/reports/%27', 404),
        ('/api', 404),
        ('/api/', 404),
        ('/api/nothing', 404),
        ('/api/reports/$id/nothing', 404),
        ('/photos', 404),
        ('/photos/x', 404),
        ('/photos/../api/me', 200),
      ]) {
        await ann.send(pothole('1', at: clock.time));
        expect((await ask('GET', path)).$1, status, reason: path);
      }
      expect((await ask('DELETE', '/api/comments/x')).$1, 404);
      expect((await ask('DELETE', '/api/comments/-1')).$1, 404);
      expect((await ask('DELETE', '/api/comments/99999999999999999999')).$1, 404);
      expect((await ask('POST', '/api/me')).$1, 404);
    });

    test('gives a report no ID that is too short, too long or strange', () async {
      for (final bad in ['short', 'a' * 65, 'a b c d e f g h i j', '${'a' * 20}%0A', '..%2F' * 5]) {
        final (status, _) = await ask('PUT', '/api/reports/$bad', report());
        expect(status, 400, reason: bad);
      }
      expect(server.count('reports'), 0);
    });
  });

  group('a photo', () {
    Future<http.Response> send(List<int> photo) async {
      await ann.setAvatar(photo);
      return server.ask('GET', (await ann.me()).avatar!);
    }

    List<int> webp(String kind, List<int> size) => [
      ...ascii.encode('RIFF\x00\x00\x00\x00WEBP$kind\x00\x00\x00\x00'),
      ...size,
      ...Uint8List(8),
    ];

    test('is what its first bytes say', () async {
      for (final (photo, type) in [
        (jpeg, 'image/jpeg'),
        (png(1, 1), 'image/png'),
        (webp('VP8L', [0x2F]), 'image/webp'),
      ]) {
        final answer = await send(photo);
        expect(answer.statusCode, 200);
        expect(answer.bodyBytes, photo);
        expect(answer.headers, containsPair('content-type', type));
        expect(answer.headers, containsPair('x-content-type-options', 'nosniff'));
        expect(answer.headers, containsPair('content-security-policy', "default-src 'none'"));
        expect(answer.headers['cache-control'], contains('immutable'));
      }
      for (final other in [
        <int>[],
        [0xFF, 0xD8],
        ascii.encode('<svg onload="alert(1)">'),
        ascii.encode('GIF89a'),
        ascii.encode('RIFF____WAVE'),
        ascii.encode('%PDF-1.7'),
      ]) {
        await expectLater(ann.setAvatar(other), refused(400, field: 'photo'));
      }
      expect((await ask('PUT', '/api/me/avatar', {'photo': 'not base64!'})).$1, 400);
    });

    test('has at most 5 MB', () async {
      final largest = Uint8List(maxPhotoBytes)..setAll(0, jpeg);
      expect((await send(largest)).bodyBytes, hasLength(maxPhotoBytes));
      final larger = Uint8List(maxPhotoBytes + 1)..setAll(0, jpeg);
      await expectLater(ann.setAvatar(larger), refused(413, field: 'photo'));
      expect(server.count('photos'), 1);
    });

    test('has no more pixels than a phone can show', () async {
      List<int> jpegOf(int width, int height, [int kind = 0xC0]) => [
        ...[0xFF, 0xD8, 0xFF, 0xE0, 0, 4, 1, 2], // Something before it
        ...[0xFF, 0xC4, 0, 3, 0], // Tables, which look like it
        ...[0, 0, 0xFF, 0xFF, kind, 0, 17, 8],
        ...[height >> 8, height & 255, width >> 8, width & 255, 3],
      ];
      // The size less one, in 14 bits each or in 24.
      List<int> lossless(int width, int height) => (ByteData(
        4,
      )..setUint32(0, width - 1 | (height - 1) << 14, Endian.little)).buffer.asUint8List();
      List<int> extended(int width, int height) => [
        for (final side in [width, height])
          for (var i = 0; i < 3; i++) (side - 1) >> (8 * i) & 255,
      ];
      const most = maxPhotoSide, more = maxPhotoSide + 1;
      final kinds = <List<int> Function(int, int)>[
        png,
        jpegOf,
        (width, height) => jpegOf(width, height, 0xC2),
        (width, height) => webp('VP8 ', [
          ...[0, 0, 0, 0x9D, 1, 0x2A],
          ...[width & 255, width >> 8, height & 255, height >> 8],
        ]),
        (width, height) => webp('VP8L', [0x2F, ...lossless(width, height)]),
        (width, height) => webp('VP8X', [0, 0, 0, 0, ...extended(width, height)]),
      ];
      for (final photo in kinds) {
        expect((await send(photo(most, 1))).statusCode, 200);
        expect((await send(photo(1, most))).statusCode, 200);
        await expectLater(ann.setAvatar(photo(more, 1)), refused(413, field: 'photo'));
        await expectLater(ann.setAvatar(photo(1, more)), refused(413, field: 'photo'));
      }
      // All of a WebP with 16383 black pixels on each side. It takes 1 GB to show it.
      final black = base64Decode('UklGRhQAAABXRUJQVlA4TAgAAAAv/r//D4iICA==');
      await expectLater(ann.setAvatar(black), refused(413, field: 'photo'));
    });

    test('that does not say how large it is is refused', () async {
      for (final broken in [
        [0xFF, 0xD8, 0xFF],
        [0xFF, 0xD8, for (var i = 0; i < 50; i++) 0xFF],
        [0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        [0xFF, 0xD8, 0xFF, 0xE0, 0xFF, 0xFF, 0, 0, 0, 0, 0, 0],
        png(1, 1).sublist(0, 8),
        png(1, 0),
        webp('ABCD', []),
        webp('VP8L', [0x2F, 0, 0, 0, 0]).sublist(0, 24),
        webp('VP8X', List.filled(10, 0)).sublist(0, 29),
      ]) {
        await expectLater(ann.setAvatar(broken), refused(400, field: 'photo'));
      }
    });

    test('is read part by part, as it is sent', () async {
      final photo = Uint8List(maxPhotoBytes)..setAll(0, jpeg);
      final path = Uri.parse((await ann.setAvatar(photo)).avatar!);
      final answer = await server.handler(Request('GET', TestServer.address.resolveUri(path)));
      final parts = StreamIterator(answer.read());
      expect(await parts.moveNext(), isTrue);
      expect(parts.current.length, lessThan(maxPhotoBytes / 10));
      expect(parts.current, photo.sublist(0, parts.current.length));
      // There is nothing in memory to go on with.
      await ann.removeAvatar();
      expect(await parts.moveNext(), isFalse);
    });
  });

  test('nobody fills the disk in a day', () async {
    for (var i = 0; i < 200; i++) {
      await ann.send(pothole('$i', at: clock.time));
    }
    await expectLater(ann.send(pothole('200', at: clock.time)), refused(429));
    await (await server.join('Bob')).send(pothole('200', at: clock.time));
    clock.pass(const Duration(days: 1));
    await ann.send(pothole('201', at: clock.time));
  });

  test('what is refused for one reason does not count for the others', () {
    final limiter = Limiter(const Duration(minutes: 1), (_) => 'Too many', clock.call);
    limiter.count({'address': 1});
    for (var i = 0; i < 3; i++) {
      expect(() => limiter.count({'account': 1, 'address': 1}), throwsA(isA<Refused>()));
    }
    limiter.count({'account': 1});
  });

  test('asking only for the head gives no body', () async {
    await ann.setAvatar(jpeg);
    for (final path in ['/api/health', '/api/me', (await ann.me()).avatar!]) {
      final all = await server.ask('GET', path, token: ann.token);
      final head = await server.ask('HEAD', path, token: ann.token);
      expect(head.statusCode, 200);
      expect(head.bodyBytes, isEmpty);
      expect(head.headers['content-type'], all.headers['content-type']);
      expect(head.headers['content-length'], all.headers['content-length']);
    }
  });

  group('when the database', () {
    test('is broken, the user is not told how, and the log says nothing about users', () async {
      server.db.execute('PRAGMA foreign_keys = OFF');
      server.db.execute('DROP TABLE sessions');
      server.db.execute('DROP TABLE users');
      late (int, Json) answer;
      final log = await logOf(() async {
        answer = await ask('POST', '/api/login', {'email': 'ann@example.org', 'password': 'pw'});
      });
      expect(answer.$1, 500);
      expect(answer.$2['error'], isNot(contains('users')));
      expect(log, startsWith('POST /api/login: no such table: users (1)'));
      expect(log, isNot(anyOf(contains('ann@example.org'), contains('pw'))));
      await logOf(() async => expect((await ask('GET', '/api/health')).$1, 500));
    });

    test('can not be written, people can still read', () async {
      await ann.send(pothole('1', at: clock.time));
      // As when the disk is full.
      server.db.execute('''
        CREATE TRIGGER full BEFORE UPDATE ON sessions BEGIN SELECT RAISE(ABORT, 'full'); END;
      ''');
      clock.pass(const Duration(hours: 2));
      expect((await ann.reports()).items, hasLength(1));
    });

    test('is being written by another program for too long, that says so', () async {
      final folder = Directory.systemTemp.createTempSync('cityfix');
      addTearDown(() => folder.deleteSync(recursive: true));
      final here = openDatabase('${folder.path}/x.db');
      final busy = TestServer(db: here);
      final bob = await busy.join('Bob');
      final other = openDatabase('${folder.path}/x.db');
      other.execute('BEGIN IMMEDIATE');
      here.execute('PRAGMA busy_timeout = 20');
      await logOf(() => expectLater(bob.rename('Bobby'), refused(503)));
      expect((await bob.me()).name, 'Bob');
      other.execute('ROLLBACK');
      expect((await bob.rename('Bobby')).name, 'Bobby');
      other.close();
      busy.close();
    });
  });
}
