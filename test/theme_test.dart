import 'dart:math';

import 'package:cityfix/theme.dart';
import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// How well one color can be seen on the other, from 1 to 21. Text needs 4.5, and what is large 3.
double _contrast(Color a, Color b) {
  final (one, other) = (a.computeLuminance(), b.computeLuminance());
  return (max(one, other) + 0.05) / (min(one, other) + 0.05);
}

void main() {
  for (final brightness in Brightness.values) {
    final colors = cityFixTheme(brightness).colorScheme;

    test('text can be read in ${brightness.name} mode', () {
      final surfaces = {
        'surface': colors.surface,
        'card': colors.surfaceContainerLow,
        'bar': colors.surfaceContainer,
        'dialog': colors.surfaceContainerHigh,
        'highest': colors.surfaceContainerHighest,
      };
      final texts = {
        'text': colors.onSurface,
        'less important text': colors.onSurfaceVariant,
        'button': colors.primary,
        'error': colors.error,
      };
      for (final MapEntry(key: where, value: back) in surfaces.entries) {
        for (final MapEntry(key: what, value: text) in texts.entries) {
          expect(_contrast(text, back), greaterThanOrEqualTo(4.5), reason: '$what on $where');
        }
      }
      for (final (what, text, back) in [
        ('app bar', colors.onPrimaryContainer, colors.primaryContainer),
        ('filled button', colors.onPrimary, colors.primary),
        ('tonal button', colors.onSecondaryContainer, colors.secondaryContainer),
        ('tertiary', colors.onTertiaryContainer, colors.tertiaryContainer),
        ('badge', colors.onError, colors.error),
        ('error message', colors.onErrorContainer, colors.errorContainer),
        ('message', colors.onInverseSurface, colors.inverseSurface),
        ('button in a message', colors.inversePrimary, colors.inverseSurface),
      ]) {
        expect(_contrast(text, back), greaterThanOrEqualTo(4.5), reason: what);
      }
    });

    test('a status can be read and seen in ${brightness.name} mode', () {
      for (final status in ReportStatus.values) {
        final (:back, :text) = statusColors(status, brightness);
        expect(_contrast(text, back), greaterThanOrEqualTo(4.5), reason: status.label);
        expect(_contrast(back, colors.surface), greaterThanOrEqualTo(3), reason: status.label);
      }
    });
  }
}
