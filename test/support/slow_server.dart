import 'dart:async';

import 'package:cityfix_server/testing.dart';
import 'package:http/http.dart' as http;

/// The test server on a slow network: its answers wait until the test lets them through.
class SlowServer extends TestServer {
  SlowServer({super.now, super.area});

  /// The paths, such as `/api/stats`, that have to wait.
  final slow = <String>{};

  /// The answers that wait, oldest first. Complete one to let it through.
  final waiting = <Completer<void>>[];

  late final http.Client _slowly = _SlowClient(this, super.httpClient);

  @override
  http.Client get httpClient => _slowly;
}

class _SlowClient extends http.BaseClient {
  _SlowClient(this.server, this.inner);

  final SlowServer server;
  final http.Client inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final answer = await inner.send(request);
    if (server.slow.contains(request.url.path)) {
      final wait = Completer<void>();
      server.waiting.add(wait);
      await wait.future;
    }
    return answer;
  }
}
