import 'package:flutter/foundation.dart';

/// Tells the lists, the map and the numbers that a report was added, changed or removed, so that
/// they load again.
class ReportEvents extends ChangeNotifier {
  void changed() => notifyListeners();
}
