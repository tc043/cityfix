import 'dart:async';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/widgets.dart';

import 'notifier.dart';
import 'session.dart';

/// What happened to the user's reports. While the app is in front, it asks the server every minute.
class Notices extends Notifier with WidgetsBindingObserver {
  Notices(this._session) {
    WidgetsBinding.instance.addObserver(this);
    _session.addListener(_sessionChanged);
    _sessionChanged();
  }

  static const interval = Duration(minutes: 1);

  final Session _session;
  String? _owner;
  Timer? _timer;
  bool _inFront = true;
  Future<void>? _asking;

  /// Counts when [markRead] starts and when it ends. So it is odd while that is under way.
  int _marks = 0;

  /// Newest first, or null before they are loaded.
  List<Notice>? notices;
  int unread = 0;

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
    final found = await _session.client.notices();
    if (_owner != owner) return;
    // The server may not have known yet what the user has read.
    if (_marks != marks || marks.isOdd) return;
    notices = found.notices;
    unread = found.unread;
    notifyListeners();
  }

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
    notices = null;
    unread = 0;
    notifyListeners();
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
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // It is inactive for as long as something small is above it, such as a question of the phone.
    final inFront = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (inFront == _inFront) return;
    _inFront = inFront;
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_sessionChanged);
    _timer?.cancel();
    super.dispose();
  }
}
