import 'package:cityfix_shared/cityfix_shared.dart';

import 'notifier.dart';

/// Tells the lists, the map and the numbers that a report was added, changed or removed. If they
/// get to know which one, they need not ask the server for everything again.
class ReportEvents extends Notifier {
  Report? _report;
  Report? _before;

  /// The report as it is now. Null if it may be any of them, and all have to load again.
  Report? get report => _report;

  /// The same report as it was shown until now, if it was.
  Report? get before => _before;

  /// Whether the numbers and the map have changed too: they know nothing of votes and comments.
  bool get hasNewStatus => _report == null || _report!.status != _before?.status;

  void changed([Report? report, Report? before]) {
    _report = report;
    _before = before;
    notifyListeners();
  }
}
