import 'dart:async';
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

/// The largest body of a request without a photo, and with one: as base64 it is a third larger.
const _maxBody = 64 * 1024;
const _maxBodyWithPhoto = maxPhotoBytes * 4 ~/ 3 + _maxBody;

/// Of a body that is too large, this much is read and thrown away.
const _maxSkipped = 4 * _maxBodyWithPhoto;

/// How much of all bodies may be in memory while they arrive, and how much of one user's. Nobody
/// is to keep the others out.
const _maxArriving = 20 * _maxBodyWithPhoto;
const _maxArrivingOfOne = 4 * _maxBodyWithPhoto;

/// How many passwords of one address are hashed or wait for it at the same moment. It takes long,
/// and there is place for few.
const _maxPasswords = 4;

/// A photo is sent in parts of this size.
const _photoPart = 256 * 1024;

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
  final page = web == null ? null : createStaticHandler(web, defaultDocument: 'index.html');
  Future<Response> answer(Request request) async {
    if (request.url.pathSegments.firstOrNull case 'api' || 'photos') return api.answer(request);
    if (page == null) return Response.notFound('CityFix is running. The app talks to it.');
    // A new version of the app has the same file names, so a browser has to ask each time
    // whether the file that it has is still the right one.
    return (await page(request)).change(headers: const {'cache-control': 'no-cache'});
  }

  return (request) async => (await answer(request)).change(headers: _security);
}

/// Answers a request of a user, with the JSON object that came with it.
typedef _Answer = FutureOr<Response> Function(Request request, Account user, Json body);

class _Api {
  _Api(this.db, this.accounts, this.reports, DateTime Function() now, {required this.behindProxy})
    : _tries = Limiter(
        const Duration(minutes: 15),
        'Too many tries. Please wait a quarter of an hour.',
        now,
      ),
      _today = Limiter(
        const Duration(days: 1),
        'This is a lot for one day. Please go on tomorrow.',
        now,
      ) {
    _router
      ..get('/api/health', (Request _) {
        db.select('SELECT id FROM users LIMIT 1');
        return _json({'ok': true});
      })
      ..post('/api/register', _register)
      ..post('/api/login', _login)
      ..post(
        '/api/logout',
        _user((request, _, _) {
          accounts.logout(_token(request)!);
          return _json({});
        }),
      )
      ..get('/api/me', _user((_, user, _) => _json(user.toJson())))
      ..patch(
        '/api/me',
        _user((_, user, body) {
          accounts.rename(user.id, _string(body, 'name'));
          return _me(user);
        }),
      )
      ..put(
        '/api/me/avatar',
        _user(maxBody: _maxBodyWithPhoto, (_, user, body) {
          _today.count({'avatar ${user.id}': 50});
          accounts.setAvatar(user.id, _string(body, 'photo'));
          return _me(user);
        }),
      )
      ..delete(
        '/api/me/avatar',
        _user((_, user, _) {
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
        _user((_, user, _) {
          final (:notices, :unread) = reports.notices(user);
          return _json({
            'notices': [for (final n in notices) n.toJson()],
            'unread': unread,
          });
        }),
      )
      ..post(
        '/api/notices/read',
        _user((_, user, body) {
          final upTo = body['upTo'];
          if (upTo is! int) throw const Refused.invalid('upTo has to be a number');
          reports.readNotices(user, upTo);
          return _json({});
        }),
      )
      ..delete(
        '/api/comments/<id>',
        _user((request, user, _) {
          reports.removeComment(user, int.tryParse(_id(request)) ?? -1);
          return _json({});
        }),
      )
      ..get(
        '/api/reports/<id>',
        _user((request, user, _) => _json(reports.one(user, _id(request)).toJson())),
      )
      ..put('/api/reports/<id>', _user(maxBody: _maxBodyWithPhoto, _add))
      ..delete(
        '/api/reports/<id>',
        _user((request, user, _) {
          reports.remove(user, _id(request));
          return _json({});
        }),
      )
      ..put(
        '/api/reports/<id>/status',
        _user((request, user, body) {
          final status = ReportStatus.tryParse(_string(body, 'status'));
          if (status == null) throw const Refused.invalid('No such status', field: 'status');
          return _json(reports.setStatus(user, _id(request), status).toJson());
        }),
      )
      ..put(
        '/api/reports/<id>/vote',
        _user((request, user, _) => _json(reports.vote(user, _id(request), on: true).toJson())),
      )
      ..delete(
        '/api/reports/<id>/vote',
        _user((request, user, _) => _json(reports.vote(user, _id(request), on: false).toJson())),
      )
      ..get(
        '/api/reports/<id>/comments',
        _user((request, user, _) {
          final after = request.url.queryParameters['after'];
          final page = reports.comments(user, _id(request), after: after);
          return _json({
            'comments': [for (final c in page.items) c.toJson()],
            'next': page.next,
          });
        }),
      )
      ..post(
        '/api/reports/<id>/comments',
        _user((request, user, body) {
          _today.count({'comment ${user.id}': 500});
          return _json(reports.addComment(user, _id(request), _string(body, 'text')).toJson());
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

  /// Nobody means to do so much by hand. It keeps one user from filling the disk.
  final Limiter _today;
  final _router = Router(notFoundHandler: (_) => _error(404, 'There is nothing here'));

  /// How many bytes of bodies are in memory, and how many of these are from which user.
  int _arriving = 0;
  final _arrivingOf = <String?, int>{};

  /// How many passwords are under way, by address.
  final _passwords = <String, int>{};

  Future<Response> answer(Request request) async {
    try {
      return await _router(request);
    } on Refused catch (error) {
      return _refused(error);
    } on Object catch (error, trace) {
      // What went wrong is for who runs the server, not for who asked. The values that the
      // database got are for nobody.
      final what = error is SqliteException
          ? '${error.message} (${error.extendedResultCode}) in ${error.causingStatement}'
          : '$error';
      stderr.writeln('${request.method} ${request.requestedUri.path}: $what\n$trace');
      // Another program, such as the command line, is writing for too long.
      if (error is SqliteException && error.resultCode == SqlError.SQLITE_BUSY) {
        return _refused(const Refused.busy());
      }
      return _error(500, 'Something went wrong on the server. Please try again.');
    }
  }

  // -------------------------------------------------------------- accounts

  Future<Response> _register(Request request) async {
    final body = _object(await _bytes(request, _maxBody));
    final (name, email) = (_string(body, 'name'), _string(body, 'email'));
    final password = _string(body, 'password');
    return _entered(
      await _withPassword(request, () {
        _tries.count({'register ${_network(request)}': 30});
        return accounts.register(name, email, password);
      }),
    );
  }

  Future<Response> _login(Request request) async {
    final body = _object(await _bytes(request, _maxBody));
    final email = _string(body, 'email').trim();
    final password = _string(body, 'password');
    if (checkEmail(email) case final problem?) throw Refused.invalid(problem, field: 'email');
    final network = _network(request);
    // Only wrong passwords count, so a whole office can log in from one address. They count for
    // the address, or somebody else could keep a user out by trying theirs all day.
    final most = {'login $network ${email.toLowerCase()}': 10, 'login $network': 100};
    return _entered(
      await _tries.countWrong(
        most,
        () => _withPassword(request, () => accounts.login(email, password)),
      ),
    );
  }

  /// Does [work] with a password, unless this address has too many of them under way.
  Future<T> _withPassword<T>(Request request, Future<T> Function() work) async {
    final network = _network(request);
    if ((_passwords[network] ?? 0) >= _maxPasswords) throw const Refused.busy();
    _passwords[network] = (_passwords[network] ?? 0) + 1;
    try {
      return await work();
    } finally {
      _less(_passwords, network, 1);
    }
  }

  /// Takes [count] away from what is counted for [who], and forgets who has nothing left.
  static void _less<K>(Map<K, int> counts, K who, int count) {
    final rest = (counts.remove(who) ?? 0) - count;
    if (rest > 0) counts[who] = rest;
  }

  Response _entered((String, Account) entered) =>
      _json({'token': entered.$1, 'account': entered.$2.toJson()});

  Future<Response> _changePassword(Request request, Account user, Json body) async {
    final current = _string(body, 'current');
    final password = _string(body, 'password');
    // Before the tries are counted: this says nothing about the current one.
    Accounts.checkNew(password);
    final token = _token(request)!;
    await _tries.countWrong(
      {'password ${user.id}': 10},
      () =>
          _withPassword(request, () => accounts.changePassword(user.id, current, password, token)),
    );
    return _json({});
  }

  Response _me(Account user) => _json(accounts.account(user.id)!.toJson());

  // -------------------------------------------------------------- reports

  Response _list(Request request, Account user, Json _) {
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

  Response _pins(Request request, Account user, Json _) {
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

  Response _stats(Request request, Account user, Json _) {
    int number(String name, int low, int high) {
      final value = int.tryParse(request.url.queryParameters[name] ?? '');
      if (value == null || value < low || value > high) throw Refused.invalid('$name is wrong');
      return value;
    }

    // No place is more than 14 hours from UTC.
    final offset = Duration(minutes: number('offset', -14 * 60, 14 * 60));
    return _json(reports.stats(days: number('days', 1, 366), offset: offset).toJson());
  }

  Response _add(Request request, Account user, Json body) {
    final waited = body['waited'] ?? 0;
    if (waited is! int) throw const Refused.invalid('waited has to be a number', field: 'waited');
    if ((body['latitude'], body['longitude']) case (final num latitude, final num longitude)) {
      _today.count({'report ${user.id}': 200});
      final report = reports.add(
        user,
        _id(request),
        description: _string(body, 'description'),
        latitude: latitude.toDouble(),
        longitude: longitude.toDouble(),
        address: _optional(body, 'address'),
        waited: Duration(milliseconds: waited),
        photo: _optional(body, 'photo'),
      );
      return _json(report.toJson());
    }
    throw const Refused.invalid('Please choose a place', field: 'place');
  }

  Response _photo(Request request) {
    final id = _id(request);
    final row = db.first('SELECT type, length(bytes) AS length FROM photos WHERE id = ?', [id]);
    if (row == null) return _error(404, 'There is no such photo');
    final length = row['length'] as int;
    return Response.ok(
      _photoParts(id, length),
      headers: {
        'content-type': row['type'] as String,
        'content-length': '$length',
        // Another photo has another ID.
        'cache-control': 'public, max-age=31536000, immutable',
        'content-security-policy': "default-src 'none'",
      },
    );
  }

  /// The next part is read when the one before is sent. Or whoever asks for photos and does not
  /// take them would fill the memory.
  Stream<List<int>> _photoParts(String id, int length) async* {
    for (var at = 1; at <= length; at += _photoPart) {
      final row = db.first('SELECT substr(bytes, ?, ?) AS part FROM photos WHERE id = ?', [
        at,
        _photoPart,
        id,
      ]);
      if (row == null) return; // It was removed meanwhile.
      yield row['part'] as Uint8List;
    }
  }

  // -------------------------------------------------------------- helpers

  /// Lets only users ask.
  Handler _user(_Answer answer, {int maxBody = _maxBody}) => (request) async {
    final token = _token(request);
    Account? user() => token == null ? null : accounts.withToken(token);
    final before = user();
    final bytes = await _bytes(request, before == null ? 0 : maxBody, user: before?.id);
    // While that arrived, they may have been logged out or got another role. From here until the
    // data is changed, nothing else runs.
    final now = before == null ? null : user();
    if (now == null) throw const Refused.loggedOut();
    return await answer(request, now, _object(bytes));
  };

  static String _id(Request request) => request.params['id']!;

  static String? _token(Request request) {
    final header = request.headers['authorization'];
    return header != null && header.startsWith('Bearer ') ? header.substring(7) : null;
  }

  /// Where a request comes from.
  String _network(Request request) {
    // A proxy adds the address it sees at the end. What comes before it can be made up.
    final passedOn = behindProxy ? request.headers['x-forwarded-for'] : null;
    final connection = request.context['shelf.io.connection_info'] as HttpConnectionInfo?;
    final address =
        InternetAddress.tryParse(passedOn?.split(',').last.trim() ?? '') ??
        connection?.remoteAddress;
    if (address == null) return '';
    final bytes = address.rawAddress;
    // In IPv6, one customer has more addresses than anyone can count, but they start the same.
    // The old addresses are there too, after ten zeros.
    return bytes.length == 16 && bytes.take(10).any((byte) => byte != 0)
        ? '${bytes.sublist(0, 6)}'
        : address.address;
  }

  /// What comes with a request, or null if it is more than [most]. That is read all the same,
  /// since the other side looks for the answer only when it has sent everything.
  Future<Uint8List?> _bytes(Request request, int most, {String? user}) async {
    if ((request.contentLength ?? 0) > _maxSkipped) return null;
    final bytes = BytesBuilder();
    var length = 0, kept = 0;
    var busy = false;
    try {
      await for (final chunk in request.read()) {
        length += chunk.length;
        if (length > _maxSkipped) break;
        // Without a photo, everyone still gets through.
        busy |=
            length > _maxBody &&
            (_arriving > _maxArriving || (_arrivingOf[user] ?? 0) > _maxArrivingOfOne);
        if (busy || length > most) continue;
        bytes.add(chunk);
        kept += chunk.length;
        _arriving += chunk.length;
        _arrivingOf[user] = (_arrivingOf[user] ?? 0) + chunk.length;
      }
    } on IOException {
      throw const Refused.invalid('The end of the request is missing');
    } finally {
      _arriving -= kept;
      _less(_arrivingOf, user, kept);
    }
    if (busy) throw const Refused.busy();
    return length > most ? null : bytes.takeBytes();
  }

  /// The JSON object in a request, or an empty one if nothing came.
  static Json _object(Uint8List? bytes) {
    if (bytes == null) throw const Refused(413, 'This is too large');
    if (bytes.isEmpty) return const {};
    try {
      if (jsonDecode(utf8.decode(bytes)) case final Json body) return body;
    } on FormatException {
      // The same as anything else that is not an object.
    }
    throw const Refused.invalid('This is not a JSON object');
  }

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

  static Response _refused(Refused error) =>
      _error(error.statusCode, error.message, field: error.field);

  static Response _error(int status, String message, {String? field}) =>
      _json({'error': message, 'field': ?field}, status: status);
}
