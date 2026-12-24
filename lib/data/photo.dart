import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;

/// There is no photo to send, and [message] tells the user why.
class PhotoException implements Exception {
  const PhotoException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Makes a photo ready to send: a JPEG that is not too large for the server, upright, on white where
/// one can see through it, and without what the camera wrote into it, such as where it was taken.
/// Throws a [PhotoException] if [bytes] are not a photo.
Future<Uint8List> shrinkPhoto(Uint8List bytes, {int longestSide = 1600}) async {
  final (ByteBuffer, int, int) pixels;
  try {
    pixels = await _pixels(bytes, longestSide);
  } on Object {
    throw const PhotoException("CityFix can't open this photo. Please choose another one.");
  }
  // This takes longer than the user would wait for the next frame.
  return compute(_encode, pixels);
}

/// The phone itself decodes, which is quick, knows more formats and turns the photo upright.
Future<(ByteBuffer, int, int)> _pixels(Uint8List bytes, int longestSide) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(bytes),
    getTargetSize: (width, height) {
      final scale = min(1, longestSide / max(width, height));
      int side(int length) => max(1, (length * scale).round());
      return ui.TargetImageSize(width: side(width), height: side(height));
    },
  );
  try {
    final picture = (await codec.getNextFrame()).image;
    try {
      final pixels = await picture.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      return (pixels!.buffer, picture.width, picture.height);
    } finally {
      picture.dispose();
    }
  } finally {
    codec.dispose();
  }
}

/// At this quality, not even a picture of noise is too large for the server. A JPEG has no alpha:
/// the encoder puts the colors on white.
Uint8List _encode((ByteBuffer, int, int) pixels) {
  final (bytes, width, height) = pixels;
  return image.encodeJpg(
    image.Image.fromBytes(width: width, height: height, bytes: bytes, numChannels: 4),
    quality: 80,
  );
}
