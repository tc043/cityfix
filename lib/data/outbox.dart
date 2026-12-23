import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/foundation.dart';

import 'local_store.dart';
import 'report_events.dart';
import 'session.dart';

/// Sends new reports. One that can't be sent now waits on the phone until there is a network.
class Outbox extends ChangeNotifier {
  Outbox(this._session, this._store, this._events) {
    _session.addListener(_sessionChanged);
    _sessionChanged();
  }

  static final _random = Random.secure();

  final Session _session;
  final LocalStore _store;
  final ReportEvents _events;
  String? _userId;
  Timer? _again;
  bool _sending = false;

  /// The user's reports that are not sent yet, oldest first.
  List<NewReport> get waiting => _userId == null ? const [] : _store.waiting(_userId!);

  static String newId() =>
      base64Url.encode([for (var i = 0; i < 16; i++) _random.nextInt(256)]).replaceAll('=', '');

  /// Sends a report and gives true, or keeps it for later and gives false. If the server refuses
  /// it, this throws the [ApiException] and keeps nothing.
  Future<bool> send(NewReport report) async {
    try {
      await _session.client.send(report);
      _events.changed();
      return true;
    } on OfflineException {
      _store.addWaiting(_session.account!.id, report);
      _later();
      notifyListeners();
      return false;
    }
  }

  /// Tries all that wait. Call it when the network may be back.
  Future<void> sendWaiting() async {
    if (_sending || waiting.isEmpty) return;
    _sending = true;
    var sent = false;
    try {
      for (final report in waiting) {
        await _session.client.send(report);
        _store.removeWaiting(report.id);
        sent = true;
      }
    } on Exception {
      _later();
    } finally {
      _sending = false;
      if (sent) {
        _events.changed();
        notifyListeners();
      }
    }
  }

  void remove(String id) {
    _store.removeWaiting(id);
    notifyListeners();
  }

  void _later() {
    _again?.cancel();
    _again = Timer(const Duration(minutes: 1), sendWaiting);
  }

  void _sessionChanged() {
    if (_session.account?.id == _userId) return;
    _userId = _session.account?.id;
    notifyListeners();
    unawaited(sendWaiting());
  }

  @override
  void dispose() {
    _again?.cancel();
    _session.removeListener(_sessionChanged);
    super.dispose();
  }
}
