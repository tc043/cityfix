import 'dart:async';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/widgets.dart';

import 'notifier.dart';
import 'report_events.dart';
import 'session.dart';

/// What happened to what the user wrote. While the app is in front, it asks the server every minute.
/// So it is also the first to know that something has changed, or that the network is back, and
/// says so to [ReportEvents].
class Notices extends Notifier {
  Notices(this._session, this._events) {
    _lifecycle = AppLifecycleListener(onHide: () => _show(false), onShow: () => _show(true));
    _session.addListener(_sessionChanged);
    _events.addListener(_reportChanged);
    _sessionChanged();
  }

  static const interval = Duration(minutes: 1);

  final Session _session;
  final ReportEvents _events;
  late final AppLifecycleListener _lifecycle;
  String? _owner;
  Timer? _timer;
  bool _inFront = true;

  /// Whether the last question got no answer. What the lists asked did not get one either.
  bool _failed = false;
  Future<void>? _asking;

  /// Counts when [markRead] starts and when it ends. So it is odd while that is under way.
  int _marks = 0;

  /// Newest first, or null before they are loaded.
  List<Notice>? notices;
  int unread = 0;

  /// For staff: how much people have reported to them.
  int flagged = 0;

  /// Asks the server. If somebody else has just asked, this waits for the same answer.
  Future<void> refresh() {
    if (_asking case final asking?) return asking;
    late final Future<void> asking;
    asking = _ask().whenComplete(() {
      if (identical(_asking, asking)) _asking = null;
    });
    return _asking = asking;
  }

  Future<void> _ask() async {
    final owner = _owner;
    final marks = _marks;
    if (owner == null) return;
    final ({List<Notice> notices, int unread, int flagged}) found;
    try {
      found = await _session.client.notices();
    } on Object {
      if (_owner == owner) _failed = true;
      rethrow;
    }
    if (_owner != owner) return;
    // The server may not have known yet what the user has read.
    if (_marks != marks || marks.isOdd) return;
    final isNews = notices != null && _newest(found.notices) > _newest(notices!);
    final isBack = _failed;
    _failed = false;
    notices = found.notices;
    unread = found.unread;
    flagged = found.flagged;
    notifyListeners();
    if (isNews || isBack) _events.changed();
  }

  static int _newest(List<Notice> notices) => notices.firstOrNull?.id ?? 0;

  /// Marks all that are loaded as read. This is seen at once. If the server can't be told, it
  /// throws, and the next answer brings them back as they were.
  Future<void> markRead() async {
    final newest = notices?.firstOrNull;
    if (newest == null || unread == 0) return;
    notices = [
      for (final notice in notices!) Notice.fromJson({...notice.toJson(), 'read': true}),
    ];
    unread = 0;
    _marks++;
    notifyListeners();
    try {
      await _session.client.readNotices(newest.id);
    } finally {
      _marks++;
    }
  }

  void _sessionChanged() {
    if (_session.owner == _owner) return;
    _owner = _session.owner;
    _asking = null;
    _failed = false;
    notices = null;
    unread = flagged = 0;
    notifyListeners();
    _start();
  }

  /// What was reported to the staff may be gone, or whoever did it.
  void _reportChanged() {
    if (flagged > 0) _askQuietly();
  }

  void _show(bool inFront) {
    _inFront = inFront;
    _start();
  }

  void _start() {
    _timer?.cancel();
    if (_owner == null || !_inFront) return;
    _timer = Timer.periodic(interval, (_) => _askQuietly());
    _askQuietly();
  }

  /// Without an answer, it asks again in a minute.
  void _askQuietly() => unawaited(refresh().then((_) {}, onError: (_) {}));

  @override
  void dispose() {
    _lifecycle.dispose();
    _session.removeListener(_sessionChanged);
    _events.removeListener(_reportChanged);
    _timer?.cancel();
    super.dispose();
  }
}
