import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Runs a test on every screen that the app has to work on: small, on its side and wide, with small
/// and large letters, in light and dark. What does not fit fails by itself.
void testAllSizes(
  String name,
  Future<void> Function(WidgetTester tester, Size size, ThemeMode theme) body,
) {
  for (final size in const [Size(360, 640), Size(640, 360), Size(1280, 800)]) {
    for (final (scale, theme) in [
      (1.0, ThemeMode.light),
      (2.0, ThemeMode.dark),
      (2.0, ThemeMode.light),
    ]) {
      final screen = '${size.width.round()}×${size.height.round()}';
      testWidgets('$name: $screen, letters ×${scale.round()}, ${theme.name}', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await body(tester, size, theme);
      });
    }
  }
}
