import 'dart:async';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;

/// Answers the network with [handler]. Whoever connects and says nothing is dropped after [idle],
/// at most after twice as long. A request that has not come to its end after [longest] is dropped
/// too: some connect only to keep others out.
///
/// Caddy keeps a connection for two minutes. If this server did not wait longer, it could hang up
/// just when the next request comes.
Future<HttpServer> listen(
  Handler handler,
  Object host,
  int port, {
  Duration idle = const Duration(seconds: 130),
  Duration longest = const Duration(minutes: 5),
}) async {
  final server = await HttpServer.bind(host, port);
  server.idleTimeout = idle;
  io.serveRequests(
    server.map((request) => request..response.deadline = longest),
    handler,
    poweredByHeader: null,
  );
  return server;
}
