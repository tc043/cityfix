import 'dart:async';
import 'dart:convert';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'notifier.dart';
import 'preferences.dart';

/// Who is logged in, and the [client] that talks to the server for them. It is kept on the device,
/// so the app opens without a network.
class Session extends Notifier {
  Session(this.preferences, {this.httpClient}) {
    _connect(CityFixClient(_keptServer ?? defaultServer, client: httpClient));
    final token = _keptToken = preferences.text(_tokenKey);
    if (token == null) return;
    try {
      _account = Account.fromJson(jsonDecode(preferences.text(_accountKey) ?? '') as Json);
    } on Object {
      // Broken, or written by an app that kept it in another way: the user has to log in again.
      return;
    }
    client.token = token;
    unawaited(refresh());
  }

  static const _tokenKey = 'token';
  static const _accountKey = 'account';
  static const _serverKey = 'server';

  /// The ID of the account that the user wanted to delete, until the server shows that it is there.
  static const _removingKey = 'removing';

  final SharedPreferences preferences;

  /// What to use in place of the network, in tests.
  final http.Client? httpClient;

  /// Every login has a client of its own. So whatever is still under way for one user goes on in
  /// their name, or fails, but never becomes something that the next user did.
  late CityFixClient client;
  Account? _account;
  String? _language;
  int _entries = 0;
  Future<void> _saved = Future.value();

  /// The token that this app has kept, or found when it opened.
  String? _keptToken;

  Account? get account => _account;

  /// The user and the server, for what is kept on the device: nobody else may see it, and it goes
  /// to no other server. The email says who it is, as at the login, where small and capital letters
  /// are the same. The ID of a user is another one once the server was set up again.
  String? get owner =>
      _account == null ? null : '${_account!.email.toLowerCase()} ${server.origin}';

  /// Whether it was the server that ended the last session, and not the user.
  bool get expired => _expired;
  bool _expired = false;

  /// The [owner] of the last session, if it ended because the account is deleted.
  String? get removed => _removed;
  String? _removed;

  /// What finds out why the server ended the session.
  Future<void>? _ending;

  /// The language that the server answers in, such as `ms`.
  set language(String language) => client.language = _language = language;

  /// Set it when building the app: `--dart-define=CITYFIX_SERVER=https://cityfix.example.org`.
  static Uri get defaultServer {
    const built = String.fromEnvironment('CITYFIX_SERVER');
    if (built.isNotEmpty) return Uri.parse(built.contains('://') ? built : 'https://$built');
    // The server hands out the app for browsers itself.
    if (kIsWeb && kReleaseMode) return Uri.base.resolve('/');
    // To the Android emulator, the computer that it runs on is not localhost.
    final emulator = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return Uri.parse('http://${emulator ? '10.0.2.2' : 'localhost'}:8080');
  }

  Uri get server => client.server;

  /// Goes to another server, at an address with http or https. Nobody is logged in there yet.
  Future<void> changeServer(Uri server) {
    if (!_isServer(server)) throw ArgumentError.value(server, 'server', 'Not the address of one');
    _leave(server);
    return _save();
  }

  /// If the user goes elsewhere before the server answers, or tries again, nobody is logged in by
  /// this any more, and it ends without an error.
  Future<void> login({required String email, required String password}) =>
      _enter((client) => client.login(email: email, password: password));

  /// As [login]. It gives the client of the new user, or null if the user went elsewhere.
  Future<CityFixClient?> register({
    required String name,
    required String email,
    required String password,
  }) => _enter((client) => client.register(name: name, email: email, password: password));

  Future<CityFixClient?> _enter(Future<Account> Function(CityFixClient) ask) async {
    final entry = ++_entries;
    final client = CityFixClient(server, client: httpClient)..language = _language;
    final Account account;
    try {
      account = await ask(client);
    } on Object {
      client.close();
      if (entry != _entries) return null;
      rethrow;
    }
    if (entry != _entries) {
      unawaited(_logout(client));
      return null;
    }
    unawaited(_logout(this.client));
    _connect(client);
    _account = account;
    _expired = false;
    _removed = null;
    notifyListeners();
    await _save(isNew: true);
    return client;
  }

  /// Works without a network too: the server then forgets the session by itself, after a while.
  Future<void> logout() {
    _leave(server);
    return _save();
  }

  /// Deletes the account with all that the user wrote, and logs out. If the server says no or can't be
  /// reached, this throws, and the user stays logged in.
  Future<void> removeAccount(String password) async {
    final client = this.client;
    // Before it is sent: the answer may get lost, or the app closed. See [_end].
    await _keepRemoving(_account?.id);
    try {
      await client.removeAccount(password);
    } on ApiException catch (error) {
      if (!error.isLoggedOut) rethrow;
      await _ending;
      if (identical(client, this.client)) throw const OfflineException();
      if (_removed != null) return;
      rethrow;
    }
    // Meanwhile, somebody else may have logged in.
    if (!identical(client, this.client)) return;
    _leave(server, removed: true);
    await _save();
  }

  Future<void> _keepRemoving(String? id) async {
    try {
      await _put(_removingKey, id);
    } on Object catch (error) {
      debugPrint('The removal could not be kept: $error');
    }
  }

  /// Asks the server for the account, in case it changed there.
  Future<void> refresh() async {
    final before = _account;
    if (before == null) return;
    final removing = preferences.text(_removingKey);
    try {
      final now = await client.me();
      if (removing != null) unawaited(_keepRemoving(null));
      // What the user changed meanwhile is newer than this answer.
      if (identical(_account, before)) accountChanged(now);
    } on Object {
      // Without a network, what is known has to do.
    }
  }

  /// Call this with what the server answers to a change of the account.
  void accountChanged(Account account) {
    if (_account?.id != account.id) return;
    _account = account;
    notifyListeners();
    unawaited(_save());
  }

  void _connect(CityFixClient client) {
    this.client = client
      ..language = _language
      ..onLoggedOut = () {
        final token = client.token;
        client.token = null;
        if (!identical(client, this.client) || _account == null) return;
        _ending = _end(client, token);
      };
  }

  /// The server has ended the session. If the user wanted to delete the account and no answer came,
  /// that may be why, but so may a new password. What waits on the phone goes only in the first case,
  /// so the server has to say that the account is gone.
  Future<void> _end(CityFixClient client, String? token) async {
    final id = _account!.id;
    var removed = false;
    if (preferences.text(_removingKey) == id) {
      try {
        removed = !await client.accountExists(id);
      } on OfflineException {
        // Whatever asks the server next finds out.
        client.token = token;
        return;
      } on Exception {
        // An older server can't say it.
      }
      // Meanwhile, the user may have gone elsewhere.
      if (!identical(client, this.client)) return;
    }
    _leave(server, expired: !removed, removed: removed);
    unawaited(_save());
  }

  void _leave(Uri server, {bool expired = false, bool removed = false}) {
    final last = client;
    _entries++;
    _removed = removed ? owner : null;
    _account = null;
    _expired = expired;
    _connect(CityFixClient(server, client: httpClient));
    notifyListeners();
    if (removed) unawaited(_keepRemoving(null));
    unawaited(_logout(last));
  }

  /// Tells the server that nobody needs this session any more, if it can be reached.
  static Future<void> _logout(CityFixClient client) async {
    try {
      if (client.token != null) await client.logout();
    } on Exception {
      // It ends by itself after a while.
    } finally {
      client.close();
    }
  }

  /// Keeps what is true at the end, however many changes come at once. If the device can't keep it,
  /// the app works on, and the user has to log in again next time.
  ///
  /// All tabs of a browser keep it in the same place. So if there is a login of another tab by now,
  /// only one that [isNew] replaces it.
  Future<void> _save({bool isNew = false}) => _saved = _saved.then((_) async {
    try {
      await preferences.reload();
      if (!isNew && preferences.text(_tokenKey) != _keptToken) return;
      final account = _account;
      final token = account == null ? null : client.token;
      await _put(_serverKey, server == defaultServer ? null : '$server');
      await _put(_tokenKey, token);
      _keptToken = token;
      await _put(_accountKey, account == null ? null : jsonEncode(account.toJson()));
    } on Object catch (error) {
      debugPrint('The session could not be kept: $error');
    }
  });

  Future<void> _put(String key, String? value) =>
      value == null ? preferences.remove(key) : preferences.setString(key, value);

  Uri? get _keptServer {
    final server = Uri.tryParse(preferences.text(_serverKey) ?? '');
    return server != null && _isServer(server) ? server : null;
  }

  static bool _isServer(Uri uri) =>
      (uri.isScheme('http') || uri.isScheme('https')) && uri.host.isNotEmpty;

  @override
  void dispose() {
    client.close();
    super.dispose();
  }
}
