import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../texts/texts.dart';
import 'preferences.dart';

/// What the user chose for this device.
class Settings extends ChangeNotifier {
  Settings(this._preferences);

  static const _themeKey = 'theme';
  static const _languageKey = 'language';
  static const _placeKey = 'place';
  static const _photoKey = 'photo';

  /// Where the map of the form starts if the phone was never found and the server is for no area:
  /// Kuala Lumpur.
  static const startPlace = LatLng(3.139, 101.6869);

  final SharedPreferences _preferences;

  /// As the phone, until the user chooses.
  ThemeMode get themeMode =>
      ThemeMode.values.asNameMap()[_preferences.text(_themeKey)] ?? ThemeMode.system;

  set themeMode(ThemeMode mode) {
    _preferences.setString(_themeKey, mode.name);
    notifyListeners();
  }

  /// The language that the user chose, or null for that of the phone.
  Locale? get language {
    final code = _preferences.text(_languageKey);
    return AppTexts.locales.where((locale) => locale.languageCode == code).firstOrNull;
  }

  set language(Locale? language) {
    language == null
        ? _preferences.remove(_languageKey)
        : _preferences.setString(_languageKey, language.languageCode);
    notifyListeners();
  }

  /// Where the phone was found last, so that a map can start there.
  LatLng? get lastPlace =>
      switch (_preferences.text(_placeKey)?.split(',').map(double.tryParse).toList()) {
        [final latitude?, final longitude?] when checkPlace(latitude, longitude) == null => LatLng(
          latitude,
          longitude,
        ),
        _ => null,
      };

  set lastPlace(LatLng? place) => place == null
      ? _preferences.remove(_placeKey)
      : _preferences.setString(_placeKey, '${place.latitude},${place.longitude}');

  /// What the last photo was for, if the app is closed before it has it.
  String? get photoFor => _preferences.text(_photoKey);

  set photoFor(String? purpose) =>
      purpose == null ? _preferences.remove(_photoKey) : _preferences.setString(_photoKey, purpose);
}
