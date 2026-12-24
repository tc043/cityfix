// Makes the icons of the app for every platform from the skyline in assets/images/logo.png.
// Run it when the logo changes, and look at what comes out: dart run tool/icons.dart
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:image/image.dart';

/// Where the skyline is in the logo, without the name below it: that can't be read in an icon.
const _skyline = Rectangle(274, 353, 524, 264);

const _android = 'android/app/src/main/res';

/// How many pixels a point has.
const _densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};

late final Image _drawing;

void main() {
  _drawing = _cutOut(decodePng(File('assets/images/logo.png').readAsBytesSync())!);

  for (final MapEntry(key: name, value: density) in _densities.entries) {
    // Android 8 and later cut out a shape of their own. They show at least a circle that is
    // 66 of the 108 points wide.
    final layer = _icon((108 * density).round(), width: 0.58);
    _save('$_android/mipmap-$name/ic_launcher_foreground.png', layer);
    final old = _icon((48 * density).round(), width: 0.78, plate: 0.92, corner: 0.2);
    _save('$_android/mipmap-$name/ic_launcher.png', old);
  }

  for (final apple in ['ios', 'macos']) {
    final folder = '$apple/Runner/Assets.xcassets/AppIcon.appiconset';
    final contents = jsonDecode(File('$folder/Contents.json').readAsStringSync()) as Map;
    for (final icon in (contents['images'] as List).cast<Map<Object?, Object?>>()) {
      final points = double.parse((icon['size']! as String).split('x').first);
      final size = (points * int.parse((icon['scale']! as String).replaceAll('x', ''))).round();
      final image = apple == 'ios'
          // The App Store takes no icon with transparent parts.
          ? _icon(size, width: 0.84, plate: 1).convert(numChannels: 3)
          : _icon(size, width: 0.66, plate: 0.8, corner: 0.18);
      _save('$folder/${icon['filename']}', image);
    }
  }

  _save('web/favicon.png', _icon(32, width: 1));
  for (final size in [192, 512]) {
    _save('web/icons/Icon-$size.png', _icon(size, width: 0.84, plate: 1, corner: 0.2));
    // The browser cuts out a shape. The circle in the middle that is 80 % wide always shows.
    _save('web/icons/Icon-maskable-$size.png', _icon(size, width: 0.68, plate: 1));
  }

  final sizes = [16, 24, 32, 48, 64, 128, 256];
  final images = [for (final size in sizes) _icon(size, width: size < 48 ? 1 : 0.9)];
  File('windows/runner/resources/app_icon.ico').writeAsBytesSync(IcoEncoder().encodeImages(images));
}

void _save(String path, Image image) => File(path)
  ..createSync(recursive: true)
  ..writeAsBytesSync(encodePng(image, level: 9));

/// The skyline on a white plate, or on nothing. [width] and [plate] are parts of [size], and
/// [corner] is a part of the plate.
Image _icon(int size, {required double width, double plate = 0, double corner = 0}) {
  // Drawn larger and made smaller at the end, for smooth edges.
  final scale = size < 256 ? 4 : 2;
  final canvas = Image(width: size * scale, height: size * scale, numChannels: 4);
  if (plate > 0) {
    final side = (canvas.width * plate).round();
    final from = (canvas.width - side) ~/ 2;
    fillRect(
      canvas,
      x1: from,
      y1: from,
      x2: from + side - 1,
      y2: from + side - 1,
      color: ColorRgba8(255, 255, 255, 255),
      radius: side * corner,
    );
  }
  final skyline = copyResize(
    _drawing,
    width: (canvas.width * width).round(),
    interpolation: Interpolation.average,
  );
  compositeImage(canvas, skyline, center: true);
  return copyResize(canvas, width: size, height: size, interpolation: Interpolation.average);
}

/// The green lines without the grey behind them.
Image _cutOut(Image logo) {
  final image = Image(width: _skyline.width, height: _skyline.height, numChannels: 4);
  for (final pixel in image) {
    final from = logo.getPixel(_skyline.left + pixel.x, _skyline.top + pixel.y);
    final (r, g, b) = (from.r, from.g, from.b);
    final colorful = [r, g, b].reduce(max) - [r, g, b].reduce(min);
    // Grey has no color at all, and the dark green lines have 100 or more.
    final alpha = ((colorful - 12) / 80).clamp(0.0, 1.0);
    if (alpha == 0) continue;
    num without(num channel) => ((channel - (1 - alpha) * 235) / alpha).clamp(0, 255);
    pixel.setRgba(without(r), without(g), without(b), alpha * 255);
  }
  return image;
}
