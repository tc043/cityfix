import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;

const _longestSide = 1600;

/// Makes a photo smaller, turns it upright and leaves out what the camera wrote into it, such as
/// where it was taken.
Future<Uint8List> shrinkPhoto(Uint8List bytes) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (width, height) {
      final longest = width > height ? width : height;
      if (longest <= _longestSide) return const ui.TargetImageSize();
      return width > height
          ? const ui.TargetImageSize(width: _longestSide)
          : const ui.TargetImageSize(height: _longestSide);
    },
  );
  final picture = (await codec.getNextFrame()).image;
  final pixels = await picture.toByteData();
  final (width, height) = (picture.width, picture.height);
  picture.dispose();
  codec.dispose();
  return compute(_encode, (pixels!.buffer, width, height));
}

Uint8List _encode((ByteBuffer, int, int) picture) {
  final (pixels, width, height) = picture;
  return image.encodeJpg(
    image.Image.fromBytes(width: width, height: height, bytes: pixels, numChannels: 4),
    quality: 80,
  );
}
