import 'dart:async';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/widgets.dart';

import 'session.dart';

/// What happened to the user's reports. While the app is open, it asks the server every minute.
class Notices extends ChangeNotifier with WidgetsBindingObserver {
  Notices(this._session) {
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_sessionChanged);
    _sessionChanged();
  }

  static const interval = Duration(minutes: 1);

  final Session _session;
  String? _userId;
  Timer? _timer;

  /// Newest first, or null before they are loaded.
  List<Notice>? notices;
  int unread = 0;

  Future<void> refresh() async {
    final userId = _userId;
    if (userId == null) return;
    final found = await _session.client.notices();
    if (_userId != userId) return;
    notices = found.notices;
    unread = found.unread;
    notifyListeners();
  }

  /// Marks all that are loaded as read.
  Future<void> markRead() async {
    final newest = notices?.firstOrNull;
    if (newest == null || unread == 0) return;
    await _session.client.readNotices(newest.id);
    await refresh();
  }

  void _sessionChanged() {
    if (_session.account?.id == _userId) return;
    _userId = _session.account?.id;
    notices = null;
    unread = 0;
    notifyListeners();
    _start();
  }

  void _start() {
    _timer?.cancel();
    if (_userId == null) return;
    _timer = Timer.periodic(interval, (_) => _ask());
    _ask();
  }

  void _ask() => unawaited(refresh().then((_) {}, onError: (_) {}));

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _start();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_sessionChanged);
    _timer?.cancel();
    super.dispose();
  }
}
