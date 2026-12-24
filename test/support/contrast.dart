import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// How well one color can be seen on the other, from 1 to 21. Text needs 4.5, and what is large or
/// a symbol needs 3.
double contrast(Color a, Color b) {
  final (one, other) = (a.computeLuminance(), b.computeLuminance());
  return (max(one, other) + 0.05) / (min(one, other) + 0.05);
}

/// Every text on the screen can be read, going by its color and that of what is behind it. Flutter's
/// own `textContrastGuideline` looks at the pixels, and small letters have hardly one in full color.
void expectReadable(WidgetTester tester) {
  var texts = 0;
  for (final element
      in find.byWidgetPredicate((w) => w is RichText || w is EditableText).evaluate()) {
    final (style, text) = switch (element.widget) {
      RichText(:final text) => (text.style, text.toPlainText()),
      EditableText(:final style, :final controller) => (style, controller.text),
      _ => (null, ''),
    };
    final behind = _behind(element);
    if (style?.color == null || behind == null) continue;
    texts++;
    expect(
      contrast(Color.alphaBlend(style!.color!, behind), behind),
      greaterThanOrEqualTo(style.fontFamily == 'MaterialIcons' ? 3 : 4.5),
      reason: '"$text", ${style.color} on $behind',
    );
  }
  expect(texts, isPositive);
}

/// The color behind a widget, or null if it can't be used now: that may be pale.
Color? _behind(Element element) {
  final layers = <Color>[];
  var isOff = false;
  element.visitAncestorElements((above) {
    final color = switch (above.widget) {
      ButtonStyleButton(enabled: false) => null,
      IconButton(onPressed: null) => null,
      Material(type: MaterialType.transparency) => Colors.transparent,
      Material(:final color) => color ?? Theme.of(above).canvasColor,
      ColoredBox(:final color) => color,
      DecoratedBox(decoration: BoxDecoration(:final color)) => color ?? Colors.transparent,
      DecoratedBox(decoration: ShapeDecoration(:final color)) => color ?? Colors.transparent,
      Ink(decoration: ShapeDecoration(:final color)) => color ?? Colors.transparent,
      _ => Colors.transparent,
    };
    if (color == null) isOff = true;
    if (color != null && color.a > 0) layers.add(color);
    return !isOff && (layers.isEmpty || layers.last.a < 1);
  });
  if (isOff || layers.isEmpty) return null;
  return layers.reversed.reduce((below, above) => Color.alphaBlend(above, below));
}
