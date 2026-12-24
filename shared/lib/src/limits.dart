import 'dart:convert';

import 'package:characters/characters.dart';

/// The longest a text may be, in characters as people count them: an emoji is one. The counter of
/// a text field in the app counts like this too.
const maxNameLength = 80;
const maxEmailLength = 254;
const maxDescriptionLength = 2000;
const maxCommentLength = 1000;
const maxAddressLength = 300;

const minPasswordLength = 8;

/// bcrypt ignores what comes after this.
const maxPasswordBytes = 72;

/// The largest photo that the server takes, and the longest side of it in pixels. A small file can
/// be a picture so large that it fills the memory of every phone that shows it.
const maxPhotoBytes = 5 * 1024 * 1024;
const maxPhotoSide = 4096;

/// Without characters that show nothing: two addresses would look the same.
final _email = RegExp(
  r'^[^\s@\p{C}\p{DI}]+@[^\s@\p{C}\p{DI}]+\.[^\s@\p{C}\p{DI}]+$',
  unicode: true,
);

/// Each check gives what is wrong, in words for the user, or null. The app shows it at the
/// field, and the server checks again.
String? checkName(String name) => _checkText(name, 'Please enter your name', maxNameLength);

String? checkEmail(String email) {
  final text = email.trim();
  if (!_email.hasMatch(text)) return 'Please enter a valid email address';
  return text.length > maxEmailLength ? 'This email address is too long' : null;
}

String? checkPassword(String password) {
  if (password.length < minPasswordLength) {
    return 'The password needs at least $minPasswordLength characters';
  }
  return utf8.encode(password).length > maxPasswordBytes ? 'This password is too long' : null;
}

String? checkDescription(String text) =>
    _checkText(text, 'Please describe the problem', maxDescriptionLength);

String? checkComment(String text) => _checkText(text, 'Please write something', maxCommentLength);

String? checkPlace(double latitude, double longitude) =>
    latitude.abs() <= 90 && longitude.abs() <= 180 ? null : 'This place is not on the map';

/// Anything but spaces, control characters and characters that show nothing.
final _something = RegExp(r'[^\s\p{Cc}\p{Cf}]', unicode: true);

String? _checkText(String text, String ifEmpty, int max) {
  final trimmed = text.trim();
  if (!trimmed.contains(_something)) return ifEmpty;
  // One character can be made of any number of parts, but no emoji needs more than 16.
  return trimmed.length > max * 16 || trimmed.characters.length > max
      ? 'Please use at most $max characters'
      : null;
}
