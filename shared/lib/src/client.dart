import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'texts/english.dart';
import 'texts/texts.dart';

/// Goes up with a change that an app or a server without it can't live with. Both say theirs with
/// every request and answer, so that whoever is too old is told, and not that the network is gone.
const apiVersion = 1;

/// The header with [apiVersion].
const apiHeader = 'cityfix-api';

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

/// This is a CityFix server, but it says something that this version can't read.
class MismatchException implements Exception {
  const MismatchException({required this.appIsOlder, this.cause});

  /// Or the server is.
  final bool appIsOlder;
  final Object? cause;

  @override
  String toString() => appIsOlder ? 'The app is too old' : 'The server is too old';
}

/// Talks to the CityFix server. Every call ends in time, with the answer, an [ApiException], an
/// [OfflineException] or a [MismatchException].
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

  /// The language that the server answers in, such as `ms`. See [Texts.of].
  String? language;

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

  /// Removes the user, with all that they wrote.
  Future<void> removeAccount(String password) async {
    await _send('DELETE', '/api/me', _nothing, body: {'password': password});
    token = null;
  }

  /// Whether there still is an account with this ID. Nobody has to be logged in for this.
  Future<bool> accountExists(String id) =>
      _send('GET', '/api/accounts/${Uri.encodeComponent(id)}', (json) => json['exists']! as bool);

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

  /// The reports in a part of the map, at most 1000. Without [status], all but the rejected ones.
  Future<List<ReportPin>> pins({
    required double south,
    required double west,
    required double north,
    required double east,
    Set<ReportStatus>? status,
  }) => _send(
    'GET',
    '/api/pins',
    (json) => _list(json['pins'], ReportPin.fromJson),
    query: {
      'south': '$south',
      'west': '$west',
      'north': '$north',
      'east': '$east',
      'status': ?status?.map((status) => status.code).join(','),
    },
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

  /// Staff have to say a [reason] if it is not their own. The author is told.
  Future<void> removeReport(String id, {String? reason}) =>
      _send('DELETE', _reportPath(id), _nothing, body: {'reason': ?reason});

  /// Only for staff. A rejection needs a [note]. The author is told.
  Future<Report> setStatus(String id, ReportStatus status, {String? note}) => _send(
    'PUT',
    '${_reportPath(id)}/status',
    Report.fromJson,
    body: {'status': status.code, 'note': ?note},
  );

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

  /// Staff have to say a [reason] if it is not their own. The author is told.
  Future<void> removeComment(int id, {String? reason}) =>
      _send('DELETE', '/api/comments/$id', _nothing, body: {'reason': ?reason});

  // -------------------------------------------------------------- keeping order

  /// Tells the staff about a report, or about a comment on it. Once more replaces the first one.
  Future<void> flag(String reportId, {int? comment, required FlagReason reason, String? note}) =>
      _send(
        'POST',
        '/api/flags',
        _nothing,
        body: {'report': reportId, 'comment': ?comment, 'reason': reason.name, 'note': ?note},
      );

  /// Only for staff: what people have reported to them, the newest first.
  Future<Page<Flagged>> flagged({String? after}) => _send(
    'GET',
    '/api/flags',
    (json) => Page(_list(json['flagged'], Flagged.fromJson), json['next'] as String?),
    query: {'after': ?after},
  );

  /// Only for staff: there is nothing wrong with this report, or with this comment on it.
  Future<void> dismissFlags(String reportId, {int? comment}) =>
      _send('DELETE', '/api/flags', _nothing, body: {'report': reportId, 'comment': ?comment});

  /// The people whose reports and comments the user doesn't want to see.
  Future<List<Person>> blocked() =>
      _send('GET', '/api/blocks', (json) => _list(json['people'], Person.fromJson));
  Future<void> block(String personId) => _send('PUT', _personPath('blocks', personId), _nothing);
  Future<void> unblock(String personId) =>
      _send('DELETE', _personPath('blocks', personId), _nothing);

  /// Only for admins.
  Future<PersonDetails> person(String id) =>
      _send('GET', _personPath('people', id), PersonDetails.fromJson);

  /// Only for admins: who can't log in, the last one first.
  Future<List<PersonDetails>> suspended() =>
      _send('GET', '/api/people', (json) => _list(json['people'], PersonDetails.fromJson));

  /// Only for admins: logs somebody out everywhere, and keeps them out. Their votes go, and with
  /// [removeAll] also what they wrote.
  Future<PersonDetails> suspend(String id, {required String reason, bool removeAll = false}) =>
      _send(
        'PUT',
        '${_personPath('people', id)}/suspended',
        PersonDetails.fromJson,
        body: {'reason': reason, 'removeAll': removeAll},
      );
  Future<PersonDetails> unsuspend(String id) =>
      _send('DELETE', '${_personPath('people', id)}/suspended', PersonDetails.fromJson);

  // -------------------------------------------------------------- the rest

  /// Nobody has to be logged in for this.
  Future<About> about() => _send('GET', '/api/about', About.fromJson);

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

  /// Newest first, and how many are not read, of all. For staff, also how much people have
  /// reported to them.
  Future<({List<Notice> notices, int unread, int flagged})> notices() => _send(
    'GET',
    '/api/notices',
    (json) => (
      notices: _list(json['notices'], Notice.fromJson),
      unread: json['unread']! as int,
      flagged: json['flagged'] as int? ?? 0,
    ),
  );

  /// Marks the notices up to this one as read.
  Future<void> readNotices(int upTo) =>
      _send('POST', '/api/notices/read', _nothing, body: {'upTo': upTo});

  String _reportPath(String id) => '/api/reports/${Uri.encodeComponent(id)}';
  String _personPath(String what, String id) => '/api/$what/${Uri.encodeComponent(id)}';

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
    request.headers[apiHeader] = '$apiVersion';
    if (language case final language?) request.headers['accept-language'] = language;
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
    final other = int.tryParse(response.headers[apiHeader] ?? '');
    final ApiException refused;
    Json? json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes)) as Json;
      if (response.statusCode == 200) return read(json);
      refused = ApiException(
        response.statusCode,
        json['error']! as String,
        field: json['field'] as String?,
      );
    } on Object catch (error) {
      // The first version of the server says no number. But who is logged in has reached one before, and
      // the login page of a Wi-Fi is no JSON.
      final isFirst =
          sentToken != null && response.statusCode == 200 && (json?.isNotEmpty ?? false);
      // This is not how the server answers, so something else did.
      if (other == null && !isFirst) throw OfflineException(error);
      throw MismatchException(appIsOlder: (other ?? 0) >= apiVersion, cause: error);
    }
    // The first version of the server says this, in English, about a request that came later.
    if (other == null &&
        refused.statusCode == 404 &&
        refused.message == const EnglishTexts().nothingHere) {
      throw const MismatchException(appIsOlder: false);
    }
    if (refused.isLoggedOut && sentToken != null && sentToken == token) onLoggedOut?.call();
    throw refused;
  }
}
