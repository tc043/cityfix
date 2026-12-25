import 'dart:convert';

import 'package:characters/characters.dart';

import 'texts/texts.dart';

/// The longest a text may be, in characters as people count them: an emoji is one. The counter of
/// a text field in the app counts like this too.
const maxNameLength = 80;
const maxEmailLength = 254;
const maxDescriptionLength = 2000;
const maxCommentLength = 1000;
const maxAddressLength = 300;

/// Why staff did something, or why somebody reports a text to them.
const maxReasonLength = 500;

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
Words? checkName(String name) => _checkText(name, (t) => t.enterName, maxNameLength);

Words? checkEmail(String email) {
  final text = email.trim();
  // First the length: for 60,000 dots, the expression takes a minute, and the server stands still.
  if (text.length > maxEmailLength) return (t) => t.emailTooLong;
  return _email.hasMatch(text) ? null : (t) => t.invalidEmail;
}

Words? checkPassword(String password) {
  if (password.length < minPasswordLength) return (t) => t.passwordTooShort(minPasswordLength);
  return utf8.encode(password).length > maxPasswordBytes ? (t) => t.passwordTooLong : null;
}

Words? checkDescription(String text) =>
    _checkText(text, (t) => t.describeProblem, maxDescriptionLength);

Words? checkComment(String text) => _checkText(text, (t) => t.writeSomething, maxCommentLength);

Words? checkReason(String text) => _checkText(text, (t) => t.sayWhy, maxReasonLength);

Words? checkPlace(double latitude, double longitude) =>
    latitude.abs() <= 90 && longitude.abs() <= 180 ? null : (t) => t.placeNotOnMap;

/// Anything but spaces, control characters and characters that show nothing. The last one is the
/// empty one of the Braille signs.
final _something = RegExp(r'[^\s\p{Cc}\p{Cf}\p{DI}\u2800]', unicode: true);

Words? _checkText(String text, Words ifEmpty, int max) {
  final trimmed = text.trim();
  if (!trimmed.contains(_something)) return ifEmpty;
  // One character can be made of any number of parts, but no emoji needs more than 16.
  return trimmed.length > max * 16 || trimmed.characters.length > max
      ? (t) => t.tooLong(max)
      : null;
}
