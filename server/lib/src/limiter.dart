import 'package:cityfix_shared/cityfix_shared.dart';

import 'errors.dart';

/// Refuses what is done too often in [time]. All counts start again together, so it keeps no more
/// than what came in that time.
class Limiter {
  Limiter(this.time, this.message, this._now);

  final Duration time;

  /// What to tell the user.
  final Words message;
  final DateTime Function() _now;
  final _counts = <String, int>{};
  late DateTime _start = _now();

  /// Counts each thing in [most] once more, or refuses if one of them was done that often.
  void count(Map<String, int> most) {
    final now = _now();
    // Somebody may also have set the clock back.
    if (now.difference(_start).abs() >= time) {
      _start = now;
      _counts.clear();
    }
    // All are looked at before one is counted. Or whoever is refused could go on to fill the memory
    // with other things.
    for (final MapEntry(key: what, value: often) in most.entries) {
      if ((_counts[what] ?? 0) >= often) throw Refused(429, message);
    }
    for (final what in most.keys) {
      _counts[what] = (_counts[what] ?? 0) + 1;
    }
  }

  /// Does [work], and counts it only if it is refused.
  Future<T> countWrong<T>(Map<String, int> most, Future<T> Function() work) async {
    // Counted before the work, or many could be tried at the same moment.
    count(most);
    var wrong = false;
    try {
      return await work();
    } on Refused catch (error) {
      wrong = error.statusCode < 500;
      rethrow;
    } finally {
      if (!wrong) most.keys.forEach(forget);
    }
  }

  /// Counts [what] once less.
  void forget(String what) {
    final count = _counts.remove(what) ?? 0;
    if (count > 1) _counts[what] = count - 1;
  }
}
