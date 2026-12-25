/// A server for tests, without a network or a file.
library;

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart' as shelf;
import 'package:sqlite3/sqlite3.dart';

import 'cityfix_server.dart';
import 'src/api.dart' show oldestApi;

/// The real server, with its data in memory.
class TestServer {
  TestServer({
    DateTime Function()? now,
    Passwords passwords = const Passwords.forTests(),
    String? web,
    bool behindProxy = false,
    Area? area,
    String? contact,
    int oldest = oldestApi,
    Database? db,
  }) : db = db ?? openDatabase(),
       _now = now ?? DateTime.now {
    final accounts = Accounts(this.db, passwords: passwords, now: now);
    handler = cityFixHandler(
      this.db,
      accounts: accounts,
      now: now,
      web: web,
      behindProxy: behindProxy,
      area: area,
      contact: contact,
      oldest: oldest,
    );
  }

  static final address = Uri.parse('http://cityfix.test');

  final Database db;
  final DateTime Function() _now;

  /// What answers.
  late final shelf.Handler handler;

  /// Whether nothing gets through, as without a network.
  bool offline = false;

  /// How many requests came, by method and path, such as `GET /api/reports`.
  final requests = <String, int>{};

  /// What talks to this server instead of the network.
  late final http.Client httpClient = _HandlerClient(this);

  CityFixClient client() => CityFixClient(address, client: httpClient, now: _now);

  /// A new user who is logged in, with an email such as `ann@example.org`. They registered some time
  /// [ago], so that they can vote.
  Future<CityFixClient> join(
    String name, {
    Role role = Role.user,
    Duration ago = const Duration(days: 2),
  }) async {
    final user = client();
    final email = '${name.toLowerCase()}@example.org';
    final account = await user.register(name: name, email: email, password: 'password of $name');
    db.execute('UPDATE users SET role = ?, created_at = ? WHERE id = ?', [
      role.name,
      _now().subtract(ago).millisecondsSinceEpoch,
      account.id,
    ]);
    return user;
  }

  void close() => db.close();
}

class _HandlerClient extends http.BaseClient {
  _HandlerClient(this.server);

  final TestServer server;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (server.offline) throw http.ClientException('No network', request.url);
    server.requests.update(
      '${request.method} ${request.url.path}',
      (n) => n + 1,
      ifAbsent: () => 1,
    );
    final body = await request.finalize().toBytes();
    final response = await server.handler(
      shelf.Request(request.method, request.url, headers: request.headers, body: body),
    );
    return http.StreamedResponse(
      response.read(),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }
}
