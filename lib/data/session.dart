import 'dart:async';
import 'dart:convert';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Who is logged in, and the [client] that talks to the server for them. It is kept on the device,
/// so the app opens without a network.
class Session extends ChangeNotifier {
  Session(this.preferences, {this.httpClient}) {
    final account = preferences.getString(_accountKey);
    _connect(Uri.tryParse(preferences.getString(_serverKey) ?? '') ?? defaultServer);
    client.token = preferences.getString(_tokenKey);
    if (client.token != null && account != null) {
      _account = Account.fromJson(jsonDecode(account) as Json);
      unawaited(refresh());
    }
  }

  static const _tokenKey = 'token';
  static const _accountKey = 'account';
  static const _serverKey = 'server';

  final SharedPreferences preferences;

  /// What to use in place of the network, in tests.
  final http.Client? httpClient;

  late CityFixClient client;
  Account? _account;

  Account? get account => _account;

  /// Set it when building the app: `--dart-define=CITYFIX_SERVER=https://cityfix.example.org`.
  static Uri get defaultServer {
    const built = String.fromEnvironment('CITYFIX_SERVER');
    if (built.isNotEmpty) return Uri.parse(built);
    // The server hands out the app for browsers itself.
    if (kIsWeb && kReleaseMode) return Uri.base.resolve('/');
    // To the Android emulator, the computer that it runs on is not localhost.
    final emulator = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return Uri.parse('http://${emulator ? '10.0.2.2' : 'localhost'}:8080');
  }

  Uri get server => client.server;

  /// Goes to another server. Nobody is logged in there yet.
  Future<void> changeServer(Uri server) async {
    await _forget();
    client.close();
    _connect(server);
    await preferences.setString(_serverKey, '$server');
    notifyListeners();
  }

  Future<void> login({required String email, required String password}) async =>
      _enter(await client.login(email: email, password: password));

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async => _enter(await client.register(name: name, email: email, password: password));

  /// Works without a network too: the server then forgets the session by itself, after a while.
  Future<void> logout() async {
    unawaited(client.logout().then((_) {}, onError: (_) {}));
    await _forget();
    notifyListeners();
  }

  /// Asks the server for the account, in case it changed there.
  Future<void> refresh() async {
    try {
      accountChanged(await client.me());
    } on Exception {
      // Without a network, what is known has to do.
    }
  }

  /// Call this with what the server answers to a change of the account.
  void accountChanged(Account account) {
    if (_account?.id != account.id) return;
    _account = account;
    unawaited(preferences.setString(_accountKey, jsonEncode(account.toJson())));
    notifyListeners();
  }

  void _connect(Uri server) {
    client = CityFixClient(server, client: httpClient);
    client.onLoggedOut = () async {
      if (_account == null) return;
      await _forget();
      notifyListeners();
    };
  }

  Future<void> _enter(Account account) async {
    _account = account;
    await preferences.setString(_tokenKey, client.token!);
    await preferences.setString(_accountKey, jsonEncode(account.toJson()));
    notifyListeners();
  }

  Future<void> _forget() async {
    _account = null;
    client.token = null;
    await preferences.remove(_tokenKey);
    await preferences.remove(_accountKey);
  }
}
