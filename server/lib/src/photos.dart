import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:sqlite3/sqlite3.dart';

import 'accounts.dart';
import 'errors.dart';

/// Where the photo with this ID is on the server.
String? photoPath(Object? id) => id == null ? null : '/photos/$id';

/// Keeps a photo that came as base64, and gives its ID.
String addPhoto(Database db, String base64Text) {
  const tooLarge = Refused(413, 'This photo is too large', field: 'photo');
  // Four characters are three bytes.
  if (base64Text.length > maxPhotoBytes * 4 / 3 + 4) throw tooLarge;
  final Uint8List bytes;
  try {
    bytes = base64Decode(base64Text);
  } on FormatException {
    throw const Refused.invalid('This is not a photo', field: 'photo');
  }
  final type = _typeOf(bytes);
  final side = photoSide(bytes);
  // One that does not say how large it is could be so large that no phone can show it.
  if (type == null || side == 0) {
    throw const Refused.invalid('Please choose a JPEG, PNG or WebP photo', field: 'photo');
  }
  if (bytes.length > maxPhotoBytes || side > maxPhotoSide) throw tooLarge;
  final id = randomId();
  db.execute('INSERT INTO photos (id, type, bytes) VALUES (?, ?, ?)', [id, type, bytes]);
  return id;
}

/// What the first bytes say. The browser is told this, and not what the sender claims.
String? _typeOf(Uint8List bytes) {
  if (_has(bytes, 0, const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (_has(bytes, 0, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) return 'image/png';
  if (_has(bytes, 0, ascii.encode('RIFF')) && _has(bytes, 8, ascii.encode('WEBP'))) {
    return 'image/webp';
  }
  return null;
}

bool _has(Uint8List bytes, int at, List<int> expected) {
  if (bytes.length < at + expected.length) return false;
  for (var i = 0; i < expected.length; i++) {
    if (bytes[at + i] != expected[i]) return false;
  }
  return true;
}

/// The longer side of the photo in pixels, or 0 if that can't be read.
int photoSide(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final (int width, int height) = switch (_typeOf(bytes)) {
    'image/png' when bytes.length >= 24 => (data.getUint32(16), data.getUint32(20)),
    'image/webp' when _has(bytes, 12, ascii.encode('VP8 ')) && bytes.length >= 30 => (
      data.getUint16(26, Endian.little) & 0x3FFF,
      data.getUint16(28, Endian.little) & 0x3FFF,
    ),
    // Of one color, the whole photo can be 28 bytes long.
    'image/webp' when _has(bytes, 12, ascii.encode('VP8L')) && bytes.length >= 25 => (
      (data.getUint32(21, Endian.little) & 0x3FFF) + 1,
      (data.getUint32(21, Endian.little) >> 14 & 0x3FFF) + 1,
    ),
    'image/webp' when _has(bytes, 12, ascii.encode('VP8X')) && bytes.length >= 30 => (
      (data.getUint32(24, Endian.little) & 0xFFFFFF) + 1,
      (data.getUint32(26, Endian.little) >> 8) + 1,
    ),
    'image/jpeg' => _jpegSize(data),
    _ => (0, 0),
  };
  return width == 0 || height == 0 ? 0 : max(width, height);
}

(int, int) _jpegSize(ByteData data) {
  // Parts follow each other: FF, what it is, and how long it is.
  for (var at = 2; at + 9 <= data.lengthInBytes;) {
    if (data.getUint8(at) != 0xFF) {
      at++; // What does not belong there is skipped, as programs that show it do.
      continue;
    }
    switch (data.getUint8(at + 1)) {
      case 0xFF || 0x00:
        at++;
      case 0x01 || >= 0xD0 && <= 0xD8:
        at += 2; // These have no length.
      case >= 0xC0 && <= 0xCF && != 0xC4 && != 0xC8 && != 0xCC:
        return (data.getUint16(at + 7), data.getUint16(at + 5));
      default:
        at += 2 + data.getUint16(at + 2);
    }
  }
  return (0, 0);
}
