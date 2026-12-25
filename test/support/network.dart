import 'dart:convert';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:http/http.dart' as http;

/// The network between the app and a server, where a request can get stuck or another answer come.
class Network extends http.BaseClient {
  Network(this.server);

  http.Client server;

  /// Gives the answer in place of the server, throws, or gives null to ask the server.
  Future<http.Response?> Function(http.Request request)? before;

  /// What came through here, such as `PUT /api/reports/ID`.
  final requests = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add('${request.method} ${request.url.path}');
    final answer = await before?.call(request as http.Request);
    if (answer == null) return server.send(request);
    return http.StreamedResponse(
      Stream.value(answer.bodyBytes),
      answer.statusCode,
      headers: answer.headers,
    );
  }
}

/// As the server says no.
http.Response refusal(int statusCode, String message) =>
    http.Response(jsonEncode({'error': message}), statusCode);

/// As a newer server answers, which this app can't read.
http.Response get unreadable => http.Response('{}', 200, headers: {apiHeader: '${apiVersion + 1}'});
