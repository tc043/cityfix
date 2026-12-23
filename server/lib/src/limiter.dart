import 'errors.dart';

/// Lets the same thing be tried [most] times in [time].
class Limiter {
  Limiter(this.most, this.time, this._now);

  final int most;
  final Duration time;
  final DateTime Function() _now;
  final _tries = <String, ({DateTime since, int count})>{};

  /// Counts one more try, and refuses if that is too many.
  void count(String what) {
    final now = _now();
    _tries.removeWhere((_, tries) => now.difference(tries.since) >= time);
    final before = _tries[what] ?? (since: now, count: 0);
    if (before.count >= most) {
      throw const Refused(429, 'Too many tries. Please wait a quarter of an hour.');
    }
    _tries[what] = (since: before.since, count: before.count + 1);
  }
}
