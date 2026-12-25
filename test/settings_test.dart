import 'package:cityfix/data/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('works with settings that are broken', () async {
    for (final broken in <Object>['', 'here', '1', '1,2,3', '91,0', 'NaN,0', 5, true]) {
      SharedPreferences.setMockInitialValues({
        'place': broken,
        'theme': broken,
        'language': broken,
      });
      final settings = Settings(await SharedPreferences.getInstance());
      expect(settings.lastPlace, isNull, reason: '$broken');
      expect(settings.themeMode, ThemeMode.system);
      expect(settings.language, isNull);
    }
  });

  test('keeps the last place for the next time', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    expect(Settings(preferences).lastPlace, isNull);
    Settings(preferences).lastPlace = const LatLng(-33.8688, 151.2093);
    expect(Settings(preferences).lastPlace, const LatLng(-33.8688, 151.2093));
  });
}
