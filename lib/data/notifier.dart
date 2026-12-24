import 'package:flutter/foundation.dart';

/// A [ChangeNotifier] for what waits for the network: an answer may still come when the app is
/// closed already, and then there is nobody to tell.
abstract class Notifier extends ChangeNotifier {
  bool _closed = false;

  @override
  void notifyListeners() {
    if (!_closed) super.notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
