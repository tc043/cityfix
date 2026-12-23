import 'dart:async';
import 'dart:convert';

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

/// There was no answer: no network, a wrong address or a server that is off.
class OfflineException implements Exception {
  const OfflineException([this.cause]);

  final Object? cause;

  @override
  String toString() => "Can't reach CityFix. Please check your connection.";
}

/// Talks to the CityFix server. Every call ends in time, with the answer, an [ApiException] or
/// an [OfflineException].
class CityFixClient {
  CityFixClient(this.server, {http.Client? client, this.timeout = const Duration(seconds: 15)})
    : _http = client ?? http.Client();

  /// Where the server is, such as `https://cityfix.example.org`.
  final Uri server;
  final Duration timeout;
  final http.Client _http;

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
    final json = await _send('POST', path, body: body);
    token = json['token']! as String;
    return Account.fromJson(json['account']! as Json);
  }

  Future<void> logout() async {
    await _send('POST', '/api/logout');
    token = null;
  }

  Future<Account> me() => _account('GET', '/api/me');
  Future<Account> rename(String name) => _account('PATCH', '/api/me', {'name': name});
  Future<Account> setAvatar(List<int> photo) =>
      _account('PUT', '/api/me/avatar', {'photo': base64Encode(photo)});
  Future<Account> removeAvatar() => _account('DELETE', '/api/me/avatar');

  /// Also logs out every other device of the user.
  Future<void> changePassword({required String current, required String password}) =>
      _send('POST', '/api/me/password', body: {'current': current, 'password': password});

  Future<Account> _account(String method, String path, [Json? body]) async =>
      Account.fromJson(await _send(method, path, body: body));

  // -------------------------------------------------------------- reports

  /// Without [status], all but the rejected ones. With [mine], all of the user's own.
  Future<Page<Report>> reports({
    ReportStatus? status,
    ReportSort sort = ReportSort.newest,
    bool mine = false,
    String? after,
  }) async {
    final json = await _send(
      'GET',
      '/api/reports',
      query: {'status': ?status?.code, 'sort': sort.name, if (mine) 'mine': '1', 'after': ?after},
    );
    return Page(_list(json['reports'], Report.fromJson), json['next'] as String?);
  }

  /// The reports in a part of the map, at most 1000.
  Future<List<ReportPin>> pins({
    required double south,
    required double west,
    required double north,
    required double east,
  }) async {
    final query = {'south': '$south', 'west': '$west', 'north': '$north', 'east': '$east'};
    return _list((await _send('GET', '/api/pins', query: query))['pins'], ReportPin.fromJson);
  }

  Future<Report> report(String id) async => Report.fromJson(await _send('GET', _reportPath(id)));

  /// Sending the same report again gives the one that is there.
  Future<Report> send(NewReport report) async => Report.fromJson(
    await _send(
      'PUT',
      _reportPath(report.id),
      body: {
        'description': report.description,
        'latitude': report.latitude,
        'longitude': report.longitude,
        'address': report.address,
        'createdAt': report.createdAt.toUtc().toIso8601String(),
        'photo': report.photo == null ? null : base64Encode(report.photo!),
      },
    ),
  );

  Future<void> removeReport(String id) => _send('DELETE', _reportPath(id));

  /// Only for staff.
  Future<Report> setStatus(String id, ReportStatus status) async => Report.fromJson(
    await _send('PUT', '${_reportPath(id)}/status', body: {'status': status.code}),
  );

  Future<Report> vote(String id, {required bool on}) async =>
      Report.fromJson(await _send(on ? 'PUT' : 'DELETE', '${_reportPath(id)}/vote'));

  /// Newest first.
  Future<Page<Comment>> comments(String reportId, {String? after}) async {
    final path = '${_reportPath(reportId)}/comments';
    final json = await _send('GET', path, query: {'after': ?after});
    return Page(_list(json['comments'], Comment.fromJson), json['next'] as String?);
  }

  Future<Comment> addComment(String reportId, String text) async => Comment.fromJson(
    await _send('POST', '${_reportPath(reportId)}/comments', body: {'text': text}),
  );

  Future<void> removeComment(int id) => _send('DELETE', '/api/comments/$id');

  // -------------------------------------------------------------- the rest

  /// [days] is how many days the trend goes back, today included.
  Future<Stats> stats({int days = 7}) async {
    final offset = DateTime.now().timeZoneOffset.inMinutes;
    return Stats.fromJson(
      await _send('GET', '/api/stats', query: {'days': '$days', 'offset': '$offset'}),
    );
  }

  /// Newest first, and how many are not read, of all.
  Future<({List<Notice> notices, int unread})> notices() async {
    final json = await _send('GET', '/api/notices');
    return (notices: _list(json['notices'], Notice.fromJson), unread: json['unread']! as int);
  }

  /// Marks the notices up to this one as read.
  Future<void> readNotices(int upTo) => _send('POST', '/api/notices/read', body: {'upTo': upTo});

  String _reportPath(String id) => '/api/reports/${Uri.encodeComponent(id)}';

  List<T> _list<T>(Object? json, T Function(Json) read) => [
    for (final item in json! as List<Object?>) read(item! as Json),
  ];

  Future<Json> _send(String method, String path, {Json? body, Map<String, String>? query}) async {
    final request = http.Request(
      method,
      server.resolveUri(Uri(path: path, queryParameters: query)),
    );
    if (token != null) request.headers['authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['content-type'] = 'application/json; charset=utf-8';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }
    final http.Response response;
    try {
      // A photo takes a while on a slow network.
      final limit = request.bodyBytes.length > 100000 ? timeout * 6 : timeout;
      response = await _http.send(request).then(http.Response.fromStream).timeout(limit);
    } on Exception catch (error) {
      throw OfflineException(error);
    }
    final Json json;
    try {
      json = switch (response.bodyBytes.isEmpty
          ? null
          : jsonDecode(utf8.decode(response.bodyBytes))) {
        null => const {},
        final Json object => object,
        _ => throw const FormatException('Not an object'),
      };
    } on FormatException catch (error) {
      // Something else answers at this address, such as the login page of a hotel's Wi-Fi.
      throw OfflineException(error);
    }
    if (response.statusCode >= 400) {
      final sent = request.headers['authorization'];
      if (response.statusCode == 401 && sent != null && sent == 'Bearer $token') {
        onLoggedOut?.call();
      }
      throw ApiException(
        response.statusCode,
        json['error'] as String? ?? 'Something went wrong on the server. Please try again.',
        field: json['field'] as String?,
      );
    }
    return json;
  }
}
