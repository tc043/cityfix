import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_static/shelf_static.dart';
import 'package:sqlite3/sqlite3.dart';

import 'accounts.dart';
import 'database.dart';
import 'errors.dart';
import 'limiter.dart';
import 'reports.dart';

/// A request with a photo is the largest. As base64, that is a third more.
const _maxBody = maxPhotoBytes * 4 ~/ 3 + 64 * 1024;

const _security = {
  'x-content-type-options': 'nosniff',
  'referrer-policy': 'strict-origin-when-cross-origin',
  'x-frame-options': 'DENY',
};

/// Answers everything: the API under `/api`, the photos, and the app for browsers if [web] is
/// the folder it was built to.
Handler cityFixHandler(
  Database db, {
  Accounts? accounts,
  DateTime Function()? now,
  String? web,
  bool behindProxy = false,
}) {
  final api = _Api(
    db,
    accounts ?? Accounts(db, now: now),
    Reports(db, now: now),
    now ?? DateTime.now,
    behindProxy: behindProxy,
  );
  final page = web == null
      ? null
      : createStaticHandler(web, defaultDocument: 'index.html', serveFilesOutsidePath: false);
  Future<Response> answer(Request request) async {
    if (request.url.pathSegments.firstOrNull case 'api' || 'photos') return api.answer(request);
    return page?.call(request) ?? Response.notFound('CityFix is running. The app talks to it.');
  }

  return (request) async => (await answer(request)).change(headers: _security);
}

class _Api {
  _Api(this.db, this.accounts, this.reports, DateTime Function() now, {required this.behindProxy})
    : _tries = Limiter(20, const Duration(minutes: 15), now) {
    _router
      ..get('/api/health', (Request _) => _json({'ok': true}))
      ..post('/api/register', _register)
      ..post('/api/login', _login)
      ..post(
        '/api/logout',
        _user((request, user) {
          accounts.logout(_token(request)!);
          return _json({});
        }),
      )
      ..get('/api/me', _user((_, user) => _json(user.toJson())))
      ..patch(
        '/api/me',
        _user((request, user) async {
          accounts.rename(user.id, await _text(request, 'name'));
          return _me(user);
        }),
      )
      ..put(
        '/api/me/avatar',
        _user((request, user) async {
          accounts.setAvatar(user.id, await _text(request, 'photo'));
          return _me(user);
        }),
      )
      ..delete(
        '/api/me/avatar',
        _user((_, user) {
          accounts.setAvatar(user.id, null);
          return _me(user);
        }),
      )
      ..post('/api/me/password', _user(_changePassword))
      ..get('/api/reports', _user(_list))
      ..get('/api/pins', _user(_pins))
      ..get('/api/stats', _user(_stats))
      ..get(
        '/api/notices',
        _user((_, user) {
          final (:notices, :unread) = reports.notices(user);
          return _json({
            'notices': [for (final n in notices) n.toJson()],
            'unread': unread,
          });
        }),
      )
      ..post(
        '/api/notices/read',
        _user((request, user) async {
          final upTo = (await _body(request))['upTo'];
          if (upTo is! int) throw const Refused.invalid('upTo has to be a number');
          reports.readNotices(user, upTo);
          return _json({});
        }),
      )
      ..delete(
        '/api/comments/<id>',
        _user((request, user) {
          reports.removeComment(user, int.tryParse(request.params['id']!) ?? -1);
          return _json({});
        }),
      )
      ..get('/api/reports/<id>', _report((_, user, id) => _json(reports.one(user, id).toJson())))
      ..put('/api/reports/<id>', _report(_add))
      ..delete(
        '/api/reports/<id>',
        _report((_, user, id) {
          reports.remove(user, id);
          return _json({});
        }),
      )
      ..put(
        '/api/reports/<id>/status',
        _report((request, user, id) async {
          final status = ReportStatus.tryParse(await _text(request, 'status'));
          if (status == null) throw const Refused.invalid('No such status', field: 'status');
          return _json(reports.setStatus(user, id, status).toJson());
        }),
      )
      ..put(
        '/api/reports/<id>/vote',
        _report((_, user, id) {
          return _json(reports.vote(user, id, on: true).toJson());
        }),
      )
      ..delete(
        '/api/reports/<id>/vote',
        _report((_, user, id) {
          return _json(reports.vote(user, id, on: false).toJson());
        }),
      )
      ..get(
        '/api/reports/<id>/comments',
        _report((request, user, id) {
          final page = reports.comments(user, id, after: request.url.queryParameters['after']);
          return _json({
            'comments': [for (final c in page.items) c.toJson()],
            'next': page.next,
          });
        }),
      )
      ..post(
        '/api/reports/<id>/comments',
        _report((request, user, id) async {
          return _json(reports.addComment(user, id, await _text(request, 'text')).toJson());
        }),
      )
      ..get('/photos/<id>', _photo);
  }

  final Database db;
  final Accounts accounts;
  final Reports reports;

  /// Whether another server passes the requests on, and says who they are from.
  final bool behindProxy;
  final Limiter _tries;
  final _router = Router(notFoundHandler: (_) => _error(404, 'There is nothing here'));

  Future<Response> answer(Request request) async {
    try {
      return await _router(request);
    } on Refused catch (error) {
      return _error(error.statusCode, error.message, field: error.field);
    } on Object catch (error, trace) {
      // What went wrong is for who runs the server, not for who asked.
      stderr.writeln('${request.method} ${request.requestedUri.path}: $error\n$trace');
      return _error(500, 'Something went wrong on the server. Please try again.');
    }
  }

  // -------------------------------------------------------------- accounts

  Future<Response> _register(Request request) async {
    final body = await _body(request);
    _limit(request, 'register');
    final (token, account) = await accounts.register(
      _string(body, 'name'),
      _string(body, 'email'),
      _string(body, 'password'),
    );
    return _json({'token': token, 'account': account.toJson()});
  }

  Future<Response> _login(Request request) async {
    final body = await _body(request);
    final email = _string(body, 'email');
    // Neither one address nor one account can be tried without end.
    _limit(request, 'login');
    _tries.count('login ${email.trim().toLowerCase()}');
    final (token, account) = await accounts.login(email, _string(body, 'password'));
    return _json({'token': token, 'account': account.toJson()});
  }

  Future<Response> _changePassword(Request request, Account user) async {
    final body = await _body(request);
    _tries.count('password ${user.id}');
    await accounts.changePassword(
      user.id,
      _string(body, 'current'),
      _string(body, 'password'),
      _token(request)!,
    );
    return _json({});
  }

  Response _me(Account user) => _json(accounts.account(user.id)!.toJson());

  // -------------------------------------------------------------- reports

  Response _list(Request request, Account user) {
    final query = request.url.queryParameters;
    final status = ReportStatus.tryParse(query['status']);
    if (status == null && query.containsKey('status')) {
      throw const Refused.invalid('No such status');
    }
    final page = reports.list(
      user,
      status: status,
      sort: query['sort'] == ReportSort.votes.name ? ReportSort.votes : ReportSort.newest,
      mine: query['mine'] == '1',
      after: query['after'],
    );
    return _json({
      'reports': [for (final r in page.items) r.toJson()],
      'next': page.next,
    });
  }

  Response _pins(Request request, Account user) {
    double side(String name) {
      final value = double.tryParse(request.url.queryParameters[name] ?? '');
      if (value == null || !value.isFinite) throw Refused.invalid('$name has to be a number');
      return value;
    }

    final pins = reports.pins(side('south'), side('west'), side('north'), side('east'));
    return _json({
      'pins': [for (final pin in pins) pin.toJson()],
    });
  }

  Response _stats(Request request, Account user) {
    int number(String name, int low, int high) {
      final value = int.tryParse(request.url.queryParameters[name] ?? '');
      if (value == null || value < low || value > high) throw Refused.invalid('$name is wrong');
      return value;
    }

    // No place is more than 14 hours from UTC.
    final offset = Duration(minutes: number('offset', -14 * 60, 14 * 60));
    return _json(reports.stats(days: number('days', 1, 366), offset: offset).toJson());
  }

  Future<Response> _add(Request request, Account user, String id) async {
    final body = await _body(request);
    if ((body['latitude'], body['longitude']) case (final num latitude, final num longitude)) {
      final report = reports.add(
        user,
        id,
        description: _string(body, 'description'),
        latitude: latitude.toDouble(),
        longitude: longitude.toDouble(),
        address: _optional(body, 'address'),
        createdAt: DateTime.tryParse(_optional(body, 'createdAt') ?? ''),
        photo: _optional(body, 'photo'),
      );
      return _json(report.toJson());
    }
    throw const Refused.invalid('Please choose a place', field: 'place');
  }

  Response _photo(Request request, String id) {
    final row = db.first('SELECT type, bytes FROM photos WHERE id = ?', [id]);
    if (row == null) return _error(404, 'There is no such photo');
    return Response.ok(
      row['bytes'],
      headers: {
        'content-type': row['type'] as String,
        // Another photo has another ID.
        'cache-control': 'public, max-age=31536000, immutable',
        'content-security-policy': "default-src 'none'",
      },
    );
  }

  // -------------------------------------------------------------- helpers

  Handler _user(dynamic Function(Request, Account) handle) => (request) async {
    final token = _token(request);
    final user = token == null ? null : accounts.withToken(token);
    if (user == null) throw const Refused.loggedOut();
    return await handle(request, user) as Response;
  };

  Handler _report(dynamic Function(Request, Account, String) handle) =>
      _user((request, user) => handle(request, user, request.params['id']!));

  static String? _token(Request request) {
    final header = request.headers['authorization'];
    return header != null && header.startsWith('Bearer ') ? header.substring(7) : null;
  }

  void _limit(Request request, String what) {
    // A proxy adds the address it sees at the end. What comes before it can be made up.
    final passedOn = behindProxy
        ? request.headers['x-forwarded-for']?.split(',').last.trim()
        : null;
    final connection = request.context['shelf.io.connection_info'] as HttpConnectionInfo?;
    _tries.count('$what ${passedOn ?? connection?.remoteAddress.address}');
  }

  static Future<Json> _body(Request request) async {
    const tooLarge = Refused(413, 'This is too large');
    if ((request.contentLength ?? 0) > _maxBody) throw tooLarge;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in request.read()) {
      bytes.add(chunk);
      if (bytes.length > _maxBody) throw tooLarge;
    }
    try {
      if (jsonDecode(utf8.decode(bytes.takeBytes())) case final Json body) return body;
    } on FormatException {
      // The same as anything else that is not an object.
    }
    throw const Refused.invalid('This is not a JSON object');
  }

  static Future<String> _text(Request request, String name) async =>
      _string(await _body(request), name);

  static String _string(Json body, String name) =>
      _optional(body, name) ?? (throw Refused.invalid('$name is missing', field: name));

  static String? _optional(Json body, String name) => switch (body[name]) {
    null => null,
    final String text => text,
    _ => throw Refused.invalid('$name has to be a text', field: name),
  };

  static Response _json(Json body, {int status = 200}) => Response(
    status,
    body: jsonEncode(body),
    headers: const {'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store'},
  );

  static Response _error(int status, String message, {String? field}) =>
      _json({'error': message, 'field': ?field}, status: status);
}
