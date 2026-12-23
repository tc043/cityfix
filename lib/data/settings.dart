import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the user chose for this device.
class Settings extends ChangeNotifier {
  Settings(this._preferences);

  static const _themeKey = 'theme';
  static const _placeKey = 'place';

  /// Where a map starts if the phone was never found: Kuala Lumpur.
  static const startPlace = LatLng(3.139, 101.6869);

  final SharedPreferences _preferences;

  /// As the phone, until the user chooses.
  ThemeMode get themeMode =>
      ThemeMode.values.asNameMap()[_preferences.getString(_themeKey)] ?? ThemeMode.system;

  set themeMode(ThemeMode mode) {
    _preferences.setString(_themeKey, mode.name);
    notifyListeners();
  }

  /// Where the phone was found last, so that a map can start there.
  LatLng? get lastPlace {
    final place = _preferences.getString(_placeKey)?.split(',').map(double.parse).toList();
    return place == null ? null : LatLng(place[0], place[1]);
  }

  set lastPlace(LatLng? place) => place == null
      ? _preferences.remove(_placeKey)
      : _preferences.setString(_placeKey, '${place.latitude},${place.longitude}');
}
