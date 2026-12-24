import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cityfix/data/photo.dart';
import 'package:cityfix/texts/english.dart';
import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart';

/// A picture whose left half is red and whose right half is blue.
Image redAndBlue(int width, int height) {
  final picture = Image(width: width, height: height);
  for (final pixel in picture) {
    pixel.x < width / 2 ? pixel.setRgb(255, 0, 0) : pixel.setRgb(0, 0, 255);
  }
  return picture;
}

Matcher isColor(int r, int g, int b) => predicate<Pixel>(
  (pixel) => (pixel.r - r).abs() < 12 && (pixel.g - g).abs() < 12 && (pixel.b - b).abs() < 12,
  'has the color $r, $g, $b',
);

// This also runs in a browser: flutter test --platform chrome test/data/photo_test.dart
void main() {
  Future<Image> shrink(Uint8List bytes) async {
    final jpeg = await shrinkPhoto(bytes);
    expect(jpeg.take(3), [0xFF, 0xD8, 0xFF], reason: 'It has to be a JPEG');
    expect(jpeg.length, lessThanOrEqualTo(maxPhotoBytes));
    return decodeJpg(jpeg)!;
  }

  test('makes the longest side of a photo 1600', () async {
    for (final (size, shrunk) in [
      ((3200, 1000), (1600, 500)),
      ((1000, 3200), (500, 1600)),
      ((1601, 1601), (1600, 1600)),
      ((1600, 20), (1600, 20)),
      ((3, 5), (3, 5)),
      ((1, 1), (1, 1)),
      ((8000, 1), (1600, 1)),
    ]) {
      final picture = await shrink(encodeJpg(redAndBlue(size.$1, size.$2)));
      expect((picture.width, picture.height), shrunk, reason: '$size');
    }
  });

  // What the camera writes, and where the red half is when the photo is upright.
  for (final (orientation, red, blue) in [
    (1, (0.1, 0.5), (0.9, 0.5)),
    (2, (0.9, 0.5), (0.1, 0.5)),
    (3, (0.9, 0.5), (0.1, 0.5)),
    (4, (0.1, 0.5), (0.9, 0.5)),
    (5, (0.5, 0.1), (0.5, 0.9)),
    (6, (0.5, 0.1), (0.5, 0.9)),
    (7, (0.5, 0.9), (0.5, 0.1)),
    (8, (0.5, 0.9), (0.5, 0.1)),
  ]) {
    for (final (width, height) in [(400, 200), (3200, 1600)]) {
      test('turns a photo of $width × $height with orientation $orientation upright', () async {
        final photo = redAndBlue(width, height)..exif.imageIfd.orientation = orientation;
        final picture = await shrink(encodeJpg(photo));
        final (long, short) = width > 1600 ? (1600, 800) : (400, 200);
        expect((picture.width, picture.height), orientation < 5 ? (long, short) : (short, long));
        Pixel at((double, double) place) => picture.getPixel(
          (picture.width * place.$1).round(),
          (picture.height * place.$2).round(),
        );
        expect(at(red), isColor(255, 0, 0));
        expect(at(blue), isColor(0, 0, 255));
      });
    }
  }

  test('leaves out what the camera wrote', () async {
    final photo = redAndBlue(60, 40)
      ..exif.imageIfd.make = 'Secretcam'
      ..exif.gpsIfd.setGpsLocation(latitude: 3.139, longitude: 101.6869)
      ..iccProfile = IccProfile('Mine', IccProfileCompression.none, utf8.encode('My phone'));
    final original = encodeJpg(photo);
    expect(decodeJpg(original)!.exif.gpsIfd.gpsLatitude, closeTo(3.139, 0.001));
    expect(latin1.decode(original), allOf(contains('Secretcam'), contains('My phone')));

    final jpeg = await shrinkPhoto(original);
    expect(decodeJpgExif(jpeg)?.isEmpty ?? true, isTrue);
    expect(latin1.decode(jpeg), isNot(anyOf(contains('Exif'), contains('cam'), contains('phone'))));
  });

  test('puts what is transparent on white', () async {
    final photo = Image(width: 90, height: 30, numChannels: 4);
    for (final pixel in photo) {
      pixel.setRgba(255, 0, 0, pixel.x < 30 ? 0 : (pixel.x < 60 ? 128 : 255));
    }
    final picture = await shrink(encodePng(photo));
    expect(picture.getPixel(15, 15), isColor(255, 255, 255));
    expect(picture.getPixel(45, 15), isColor(255, 127, 127));
    expect(picture.getPixel(75, 15), isColor(255, 0, 0));
  });

  test('takes other kinds of pictures', () async {
    final photo = redAndBlue(40, 20);
    for (final bytes in [encodePng(photo), encodeWebP(photo), encodeGif(photo), encodeBmp(photo)]) {
      final picture = await shrink(bytes);
      expect(picture.getPixel(5, 10), isColor(255, 0, 0));
      expect(picture.getPixel(35, 10), isColor(0, 0, 255));
    }
  });

  test('stays below the limit with a photo that is all noise', () async {
    final random = Random(1);
    int zeroOrAll() => random.nextInt(2) * 255;
    final noise = Image(width: 1600, height: 1600);
    for (final pixel in noise) {
      pixel.setRgb(zeroOrAll(), zeroOrAll(), zeroOrAll());
    }
    final picture = await shrink(encodePng(noise, level: 0));
    expect(picture.width, 1600);
  });

  test('says so if a file is not a photo', () async {
    final photo = encodeJpg(redAndBlue(40, 20));
    for (final bytes in [
      Uint8List(0),
      utf8.encode('Not a photo'),
      Uint8List.fromList([0xFF, 0xD8, 0xFF]),
      photo.sublist(0, 100),
    ]) {
      await expectLater(
        shrinkPhoto(bytes),
        throwsA(
          isA<PhotoException>().having(
            (e) => e.message(const EnglishAppTexts()),
            'message',
            contains("can't open"),
          ),
        ),
      );
    }
  });
}
