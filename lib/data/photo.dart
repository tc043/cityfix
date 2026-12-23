import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;

const _longestSide = 1600;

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
Future<Uint8List> shrinkPhoto(Uint8List bytes) async {
  final (ByteBuffer, int, int) pixels;
  try {
    pixels = await _pixels(bytes);
  } on Object {
    throw const PhotoException("CityFix can't open this photo. Please choose another one.");
  }
  // This takes longer than the user would wait for the next frame.
  return compute(_encode, pixels);
}

/// The phone itself decodes, which is quick, knows more formats and turns the photo upright.
Future<(ByteBuffer, int, int)> _pixels(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(bytes),
    getTargetSize: (width, height) {
      final scale = min(1, _longestSide / max(width, height));
      int side(int length) => max(1, (length * scale).round());
      return ui.TargetImageSize(width: side(width), height: side(height));
    },
  );
  try {
    final picture = (await codec.getNextFrame()).image;
    try {
      return ((await picture.toByteData())!.buffer, picture.width, picture.height);
    } finally {
      picture.dispose();
    }
  } finally {
    codec.dispose();
  }
}

Uint8List _encode((ByteBuffer, int, int) pixels) {
  final (buffer, width, height) = pixels;
  final bytes = buffer.asUint8List();
  // A JPEG has no alpha, and without it, what is transparent would be black. The colors are
  // multiplied with their alpha already, so the rest is white.
  for (var i = 0; i < bytes.length; i += 4) {
    final white = 255 - bytes[i + 3];
    if (white == 0) continue;
    for (var color = i; color < i + 3; color++) {
      bytes[color] = min(255, bytes[color] + white);
    }
    bytes[i + 3] = 255;
  }
  final picture = image.Image.fromBytes(
    width: width,
    height: height,
    bytes: buffer,
    numChannels: 4,
  );
  // At this quality, not even a picture of noise is too large for the server.
  return image.encodeJpg(picture, quality: 80);
}
