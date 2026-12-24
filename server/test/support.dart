import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cityfix_server/cityfix_server.dart';
import 'package:cityfix_server/testing.dart';
import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';

export 'package:cityfix_server/testing.dart';
export 'package:cityfix_shared/cityfix_shared.dart';

/// The smallest thing that looks like a JPEG: one pixel.
const jpeg = [0xFF, 0xD8, 0xFF, 0xC0, 0, 11, 8, 0, 1, 0, 1, 1, 1, 17, 0];

/// The start of a PNG of this size.
Uint8List png(int width, int height) {
  final bytes = Uint8List(40)
    ..setAll(0, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13])
    ..setAll(12, ascii.encode('IHDR'));
  bytes.buffer.asByteData()
    ..setUint32(16, width)
    ..setUint32(20, height);
  return bytes;
}

/// An ID that starts with [name], as long as they have to be.
String reportId(String name) => name.padRight(16, '_');

NewReport pothole(String name, {List<int>? photo, DateTime? at}) => NewReport(
  id: reportId(name),
  description: 'Pothole $name',
  latitude: 3.139,
  longitude: 101.6869,
  address: 'Jalan Ampang',
  createdAt: at ?? DateTime.now(),
  photo: photo,
);

/// The server refuses it with this status, and names this field.
Matcher refused(int status, {Object? field = anything, Object? message = anything}) => throwsA(
  isA<ApiException>()
      .having((e) => e.statusCode, 'status', status)
      .having((e) => e.field, 'field', field)
      .having((e) => e.message, 'message', message),
);

/// Time goes on only when a test says so.
class Clock {
  DateTime time = DateTime.utc(2026, 5, 20, 12);

  DateTime call() => time;
  void pass(Duration duration) => time = time.add(duration);
}

/// Passwords that take until a test has done what it wants meanwhile.
class SlowPasswords extends Passwords {
  SlowPasswords() : super.forTests();

  Completer<void>? _open;
  Completer<void>? _reached;

  /// The hashes that a password was compared with.
  final compared = <String>[];

  /// Starts [work], does [between] as soon as it is busy with a password, and gives the result.
  Future<T> during<T>(Future<T> Function() work, FutureOr<void> Function() between) async {
    final open = _open = Completer();
    final reached = _reached = Completer();
    final result = work();
    result.ignore();
    await reached.future;
    _open = _reached = null;
    await between();
    open.complete();
    return result;
  }

  @override
  Future<bool> check(String password, String hash) async {
    compared.add(hash);
    final open = _open;
    _reached?.complete();
    await open?.future;
    return super.check(password, hash);
  }
}

extension Asking on TestServer {
  /// Sends a request as it is, also one that the client would never send.
  Future<http.Response> ask(
    String method,
    String path, {
    String? token,
    Object? body,
    Map<String, String> headers = const {},
  }) async {
    final request = http.Request(method, TestServer.address.resolve(path));
    request.headers.addAll({'authorization': ?token == null ? null : 'Bearer $token', ...headers});
    switch (body) {
      case final List<int> bytes:
        request.bodyBytes = bytes;
      case final String text:
        request.body = text;
      case final Json json:
        request.body = jsonEncode(json);
    }
    return http.Response.fromStream(await httpClient.send(request));
  }

  int count(String table) => db.select('SELECT count(*) AS n FROM $table').first['n'] as int;
}

/// What the server writes for who runs it, while [work] is done.
Future<String> logOf(Future<void> Function() work) async {
  final log = Log();
  await log.during(work);
  return '$log';
}

/// Takes the place of the terminal.
class Log implements Stdout {
  final _text = StringBuffer();

  T during<T>(T Function() work) => IOOverrides.runZoned(work, stderr: () => this);

  @override
  void writeln([Object? object = '']) => _text.writeln(object);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  String toString() => '$_text';
}
