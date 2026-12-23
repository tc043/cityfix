import 'package:cityfix/data/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('keeps the last place for the next time', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    expect(Settings(preferences).lastPlace, isNull);
    Settings(preferences).lastPlace = const LatLng(-33.8688, 151.2093);
    expect(Settings(preferences).lastPlace, const LatLng(-33.8688, 151.2093));
  });
}
