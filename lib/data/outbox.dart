import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:cityfix_shared/cityfix_shared.dart';

import 'local_store.dart';
import 'notifier.dart';
import 'report_events.dart';
import 'session.dart';

/// Sends new reports. One that can't be sent now waits on the phone until there is a network.
///
/// It waits for the user who wrote it and the server it was meant for. If another user logs in, or
/// the user goes to another server, it stays where it is: nobody sees it or sends it until that
/// user is back on that server.
class Outbox extends Notifier {
  Outbox(this._session, this._store, this._events) {
    _session.addListener(_sessionChanged);
    _sessionChanged();
  }

  /// How long it takes until all that wait are tried again. They also are at the start, after a
  /// login and when the app comes back to the front.
  static const interval = Duration(minutes: 1);

  static final _random = Random.secure();

  final Session _session;
  final LocalStore _store;
  final ReportEvents _events;
  String? _owner;
  List<NewReport> _waiting = [];
  Map<String, String> _refused = {};
  final _underWay = <String, Future<void>>{};
  Timer? _again;

  /// The user's reports that are not sent yet, oldest first.
  List<NewReport> get waiting => UnmodifiableListView(_waiting);

  /// Why the server refused some of those that waited, by their ID. They are not sent again: only
  /// the user can [remove] them.
  Map<String, String> get refused => UnmodifiableMapView(_refused);

  /// Whether a report is on its way to the server right now.
  bool isBeingSent(String id) => _underWay.containsKey(id);

  static String newId() =>
      base64Url.encode([for (var i = 0; i < 16; i++) _random.nextInt(256)]).replaceAll('=', '');

  /// Sends a report and gives true, or keeps it for later and gives false. If the server refuses
  /// it, this throws the [ApiException] and keeps nothing. Where nothing can be kept, it also
  /// throws if the server can't be reached. It calls [onKept] at once if it is kept meanwhile.
  Future<bool> send(NewReport report, {void Function()? onKept}) async {
    final owner = _session.owner;
    if (owner == null) {
      throw ApiException(401, Texts.of(_session.client.language).logInAgain);
    }
    // Before it is sent: the system may close the app while it waits for the answer.
    final kept = _keep(owner, report);
    if (kept) onKept?.call();
    try {
      await _send(_session.client, report);
    } on Object catch (error) {
      if (!kept || _refusal(error) != null) {
        _change(() => _store.removeWaiting(report.id));
        rethrow;
      }
      if (_owner == owner && !_waiting.any((other) => other.id == report.id)) {
        _waiting.add(report);
        notifyListeners();
      }
      _later();
      return false;
    }
    _forget(report.id);
    _events.changed();
    return true;
  }

  /// Tries all that wait. Call it when the network may be back.
  Future<void> sendWaiting() async {
    final client = _session.client;
    _again?.cancel();
    var sent = false;
    for (final report in List.of(_waiting)) {
      // The user may have removed it meanwhile.
      if (!_waiting.contains(report) || _refused.containsKey(report.id)) continue;
      try {
        await _send(client, report);
        // If the user has removed it meanwhile, [remove] says so when it is gone.
        sent = sent || _waiting.contains(report);
        _forget(report.id);
      } on Object catch (error) {
        // Without a refusal, it waits on. The next one may be smaller, or have more luck.
        if (_refusal(error) case final reason?) _refuse(report.id, reason);
      }
      // Another user, or the same one with a new login, does this again.
      if (!identical(client, _session.client)) return;
    }
    if (sent) _events.changed();
    _later();
  }

  /// Removes a report that waits, so that it is never sent. If it was sent before the user had
  /// decided, or is on its way, this removes it on the server too, and throws if it can't.
  Future<void> remove(String id) async {
    final client = _session.client;
    final waits = _waiting.any((report) => report.id == id);
    final sending = _underWay[id];
    _forget(id);
    if (waits && sending == null) return;
    try {
      await sending;
    } on ApiException {
      return; // It did not get there.
    } on Exception {
      // Perhaps only the answer got lost, or this version can't read it.
    }
    try {
      await client.removeReport(id);
    } on ApiException catch (error) {
      if (error.statusCode != 404) rethrow;
    } finally {
      _events.changed();
    }
  }

  /// Removes all that waits for this owner, whose account is gone. Or it would be sent if somebody
  /// registers with the same email again.
  void forget(String owner) {
    _change(() {
      for (final report in _store.waiting(owner)) {
        _store.removeWaiting(report.id);
      }
    });
  }

  /// If the same report is on its way already, this waits for that.
  Future<void> _send(CityFixClient client, NewReport report) {
    if (_underWay[report.id] case final sending?) return sending;
    final sending = _underWay[report.id] = client.send(report).whenComplete(() {
      _underWay.remove(report.id);
      notifyListeners();
    });
    notifyListeners();
    return sending;
  }

  /// What the server says is wrong with the report itself, so that it is no use to send it again.
  /// Anything else is about the login, the address, the server or the version of the app, and may be
  /// over in a while.
  static String? _refusal(Object error) => switch (error) {
    ApiException(statusCode: 401 || 404 || 408 || 426 || 429 || >= 500) => null,
    ApiException(:final message) => message,
    _ => null,
  };

  bool _keep(String owner, NewReport report) {
    if (!_store.keeps) return false;
    try {
      _store.addWaiting(owner, report);
      return true;
    } on Object {
      return false; // The phone is full.
    }
  }

  /// If the phone can't write this now, the app sends the report again when it is next opened. That
  /// does no harm to one that has arrived or was refused. One that the user removed is sent then.
  void _change(void Function() write) {
    try {
      write();
    } on Object {
      // As above.
    }
  }

  void _forget(String id) {
    _change(() => _store.removeWaiting(id));
    _waiting.removeWhere((report) => report.id == id);
    _refused.remove(id);
    notifyListeners();
  }

  void _refuse(String id, String reason) {
    _change(() => _store.setRefused(id, reason));
    if (_waiting.any((report) => report.id == id)) _refused[id] = reason;
    notifyListeners();
  }

  void _later() {
    _again?.cancel();
    if (_waiting.length > _refused.length) _again = Timer(interval, sendWaiting);
  }

  void _sessionChanged() {
    if (_session.owner == _owner) return;
    _owner = _session.owner;
    _waiting = [if (_owner case final owner?) ..._store.waiting(owner)];
    _refused = {if (_owner case final owner?) ..._store.refused(owner)};
    notifyListeners();
    unawaited(sendWaiting());
  }

  @override
  void dispose() {
    _again?.cancel();
    _session.removeListener(_sessionChanged);
    // An answer may still come, but nothing is to be tried again.
    _owner = null;
    _waiting = [];
    super.dispose();
  }
}
