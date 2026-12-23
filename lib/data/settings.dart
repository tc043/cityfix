import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the user chose for this device.
class Settings extends ChangeNotifier {
  Settings(this._preferences);

  static const _themeKey = 'theme';

  final SharedPreferences _preferences;

  /// As the phone, until the user chooses.
  ThemeMode get themeMode =>
      ThemeMode.values.asNameMap()[_preferences.getString(_themeKey)] ?? ThemeMode.system;

  set themeMode(ThemeMode mode) {
    _preferences.setString(_themeKey, mode.name);
    notifyListeners();
  }
}
