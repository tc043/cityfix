import 'dart:async';

import 'package:http/http.dart' as http;

import 'harness.dart';

/// A server whose answers can come late or get lost, although it did what it was asked.
class UnsteadyServer extends TestServer {
  UnsteadyServer({super.now});

  @override
  late final http.Client httpClient = _UnsteadyClient(super.httpClient, this);

  /// Which answers have to wait, by a part of what was asked, and what for.
  final late = <String, Completer<void>>{};

  /// Which answers never arrive, by a part of what was asked.
  String? lost;
}

class _UnsteadyClient extends http.BaseClient {
  _UnsteadyClient(this.inner, this.server);

  final http.Client inner;
  final UnsteadyServer server;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final asked = '${request.method} ${request.url}';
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
