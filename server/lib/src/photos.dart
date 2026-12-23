import 'dart:convert';
import 'dart:typed_data';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:sqlite3/sqlite3.dart';

import 'accounts.dart';
import 'errors.dart';

/// Where the photo with this ID is on the server.
String? photoPath(Object? id) => id == null ? null : '/photos/$id';

/// Keeps a photo that came as base64, and gives its ID.
String addPhoto(Database db, String base64Text) {
  // Four characters are three bytes.
  if (base64Text.length > maxPhotoBytes * 4 / 3 + 4) {
    throw const Refused(413, 'This photo is too large', field: 'photo');
  }
  final Uint8List bytes;
  try {
    bytes = base64Decode(base64Text);
  } on FormatException {
    throw const Refused.invalid('This is not a photo', field: 'photo');
  }
  final type = _typeOf(bytes);
  if (type == null) {
    throw const Refused.invalid('Please choose a JPEG, PNG or WebP photo', field: 'photo');
  }
  final id = randomId();
  db.execute('INSERT INTO photos (id, type, bytes) VALUES (?, ?, ?)', [id, type, bytes]);
  return id;
}

/// What the first bytes say. The browser is told this, and not what the sender claims.
String? _typeOf(Uint8List bytes) {
  bool has(int at, List<int> expected) {
    if (bytes.length < at + expected.length) return false;
    for (var i = 0; i < expected.length; i++) {
      if (bytes[at + i] != expected[i]) return false;
    }
    return true;
  }

  if (has(0, [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (has(0, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) return 'image/png';
  if (has(0, ascii.encode('RIFF')) && has(8, ascii.encode('WEBP'))) return 'image/webp';
  return null;
}
