import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'harness.dart';

/// A server that can say no, and whose answers can come late or get lost, although it did what it
/// was asked.
class UnsteadyServer extends TestServer {
  UnsteadyServer({super.now});

  late final http.Client _client = _UnsteadyClient(super.httpClient, this);

  @override
  http.Client get httpClient => _client;

  /// Which answers have to wait, by a part of what was asked, and what for.
  final late = <String, Completer<void>>{};

  /// Which answers never arrive, by a part of what was asked.
  String? lost;

  /// What is refused, by a part of what was asked. It never gets to the server.
  String? refused;
}

class _UnsteadyClient extends http.BaseClient {
  _UnsteadyClient(this.inner, this.server);

  final http.Client inner;
  final UnsteadyServer server;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final asked = '${request.method} ${request.url}';
    if (server.refused case final refused? when asked.contains(refused)) {
      return http.StreamedResponse(Stream.value(utf8.encode('{"error": "Not today"}')), 409);
    }
    final response = await inner.send(request);
    for (final MapEntry(:key, :value) in server.late.entries.toList()) {
      if (asked.contains(key)) await value.future;
    }
    if (server.lost case final lost? when asked.contains(lost)) {
      throw http.ClientException('Lost', request.url);
    }
    return response;
  }
}
