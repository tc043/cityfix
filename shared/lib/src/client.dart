import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'models.dart';

/// The server said no. [message] is in words for the user.
class ApiException implements Exception {
  const ApiException(this.statusCode, this.message, {this.field});

  final int statusCode;
  final String message;

  /// The field of the form that is wrong, such as `email`, if it is one.
  final String? field;

  /// Whether the user has to log in again.
  bool get isLoggedOut => statusCode == 401;

  @override
  String toString() => message;
}

/// There was no answer, or not one from CityFix: no network, a wrong address, a server that is off
/// or the login page of a hotel's Wi-Fi.
class OfflineException implements Exception {
  const OfflineException([this.cause]);

  final Object? cause;

  @override
  String toString() => "Can't reach CityFix. Please check your connection.";
}

/// Talks to the CityFix server. Every call ends in time, with the answer, an [ApiException] or
/// an [OfflineException].
class CityFixClient {
  CityFixClient(
    this.server, {
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
    DateTime Function() now = DateTime.now,
  }) : _http = client ?? http.Client(),
       _now = now;

  /// Where the server is, such as `https://cityfix.example.org`.
  final Uri server;
  final Duration timeout;
  final http.Client _http;
  final DateTime Function() _now;

  /// What says who the user is, or null if nobody is logged in.
  String? token;

  /// Called when the server does not know [token] any more.
  void Function()? onLoggedOut;

  /// The full address of a photo or avatar.
  Uri photoUrl(String path) => server.resolve(path);

  void close() => _http.close();

  // -------------------------------------------------------------- accounts

  Future<Account> register({
    required String name,
    required String email,
    required String password,
  }) => _enter('/api/register', {'name': name, 'email': email, 'password': password});

  Future<Account> login({required String email, required String password}) =>
      _enter('/api/login', {'email': email, 'password': password});

  Future<Account> _enter(String path, Json body) async {
    final (newToken, account) = await _send(
      'POST',
      path,
      (json) => (json['token']! as String, Account.fromJson(json['account']! as Json)),
      body: body,
    );
    token = newToken;
    return account;
  }

  Future<void> logout() async {
    await _send('POST', '/api/logout', _nothing);
    token = null;
  }

  Future<Account> me() => _account('GET', '/api/me');
  Future<Account> rename(String name) => _account('PATCH', '/api/me', {'name': name});
  Future<Account> setAvatar(List<int> photo) =>
      _account('PUT', '/api/me/avatar', {'photo': base64Encode(photo)});
  Future<Account> removeAvatar() => _account('DELETE', '/api/me/avatar');

  /// Also logs out every other device of the user.
  Future<void> changePassword({required String current, required String password}) =>
      _send('POST', '/api/me/password', _nothing, body: {'current': current, 'password': password});

  Future<Account> _account(String method, String path, [Json? body]) =>
      _send(method, path, Account.fromJson, body: body);

  // -------------------------------------------------------------- reports

  /// Without [status], all but the rejected ones. With [mine], all of the user's own.
  Future<Page<Report>> reports({
    ReportStatus? status,
    ReportSort sort = ReportSort.newest,
    bool mine = false,
    String? after,
  }) => _send(
    'GET',
    '/api/reports',
    (json) => Page(_list(json['reports'], Report.fromJson), json['next'] as String?),
    query: {'status': ?status?.code, 'sort': sort.name, if (mine) 'mine': '1', 'after': ?after},
  );

  /// The reports in a part of the map, at most 1000.
  Future<List<ReportPin>> pins({
    required double south,
    required double west,
    required double north,
    required double east,
  }) => _send(
    'GET',
    '/api/pins',
    (json) => _list(json['pins'], ReportPin.fromJson),
    query: {'south': '$south', 'west': '$west', 'north': '$north', 'east': '$east'},
  );

  Future<Report> report(String id) => _send('GET', _reportPath(id), Report.fromJson);

  /// Sending the same report again gives the one that is there.
  Future<Report> send(NewReport report) => _send(
    'PUT',
    _reportPath(report.id),
    Report.fromJson,
    body: {
      'description': report.description,
      'latitude': report.latitude,
      'longitude': report.longitude,
      'address': report.address,
      // Not the time itself: the clock of a phone can be wrong.
      'waited': max(0, _now().difference(report.createdAt).inMilliseconds),
      'photo': report.photo == null ? null : base64Encode(report.photo!),
    },
  );

  Future<void> removeReport(String id) => _send('DELETE', _reportPath(id), _nothing);

  /// Only for staff.
  Future<Report> setStatus(String id, ReportStatus status) =>
      _send('PUT', '${_reportPath(id)}/status', Report.fromJson, body: {'status': status.code});

  Future<Report> vote(String id, {required bool on}) =>
      _send(on ? 'PUT' : 'DELETE', '${_reportPath(id)}/vote', Report.fromJson);

  /// Newest first.
  Future<Page<Comment>> comments(String reportId, {String? after}) => _send(
    'GET',
    '${_reportPath(reportId)}/comments',
    (json) => Page(_list(json['comments'], Comment.fromJson), json['next'] as String?),
    query: {'after': ?after},
  );

  Future<Comment> addComment(String reportId, String text) =>
      _send('POST', '${_reportPath(reportId)}/comments', Comment.fromJson, body: {'text': text});

  Future<void> removeComment(int id) => _send('DELETE', '/api/comments/$id', _nothing);

  // -------------------------------------------------------------- the rest

  /// [days] is how many days the trend goes back, today included.
  Future<Stats> stats({int days = 7}) {
    final offset = DateTime.now().timeZoneOffset.inMinutes;
    return _send(
      'GET',
      '/api/stats',
      Stats.fromJson,
      query: {'days': '$days', 'offset': '$offset'},
    );
  }

  /// Newest first, and how many are not read, of all.
  Future<({List<Notice> notices, int unread})> notices() => _send(
    'GET',
    '/api/notices',
    (json) => (notices: _list(json['notices'], Notice.fromJson), unread: json['unread']! as int),
  );

  /// Marks the notices up to this one as read.
  Future<void> readNotices(int upTo) =>
      _send('POST', '/api/notices/read', _nothing, body: {'upTo': upTo});

  String _reportPath(String id) => '/api/reports/${Uri.encodeComponent(id)}';

  static void _nothing(Json _) {}

  static List<T> _list<T>(Object? json, T Function(Json) read) => [
    for (final item in json! as List<Object?>) read(item! as Json),
  ];

  /// Asks the server, and gives what [read] makes of the answer.
  Future<T> _send<T>(
    String method,
    String path,
    T Function(Json) read, {
    Json? body,
    Map<String, String>? query,
  }) async {
    final sentToken = token;
    final tookTooLong = Completer<void>();
    final request = http.AbortableRequest(
      method,
      server.resolveUri(Uri(path: path, queryParameters: query)),
      abortTrigger: tookTooLong.future,
    );
    if (sentToken != null) request.headers['authorization'] = 'Bearer $sentToken';
    if (body != null) {
      request.headers['content-type'] = 'application/json; charset=utf-8';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }
    // A photo takes a while on a slow network.
    final limit = request.bodyBytes.length > 100000 ? timeout * 6 : timeout;
    final http.Response response;
    try {
      response = await _http.send(request).then(http.Response.fromStream).timeout(limit);
    } on Object catch (error) {
      // Stop it, or a photo would still be on its way when it is sent again.
      if (error is TimeoutException) tookTooLong.complete();
      throw OfflineException(error);
    }
    final ApiException refused;
    try {
      final json = jsonDecode(utf8.decode(response.bodyBytes)) as Json;
      if (response.statusCode == 200) return read(json);
      refused = ApiException(
        response.statusCode,
        json['error']! as String,
        field: json['field'] as String?,
      );
    } on Object catch (error) {
      // This is not how the server answers, so something else did.
      throw OfflineException(error);
    }
    if (refused.isLoggedOut && sentToken != null && sentToken == token) onLoggedOut?.call();
    throw refused;
  }
}
