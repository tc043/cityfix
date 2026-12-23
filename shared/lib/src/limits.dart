import 'dart:convert';

/// The longest a text may be, in characters.
const maxNameLength = 80;
const maxEmailLength = 254;
const maxDescriptionLength = 2000;
const maxCommentLength = 1000;
const maxAddressLength = 300;

const minPasswordLength = 8;

/// bcrypt ignores what comes after this.
const maxPasswordBytes = 72;

/// The largest photo that the server takes.
const maxPhotoBytes = 5 * 1024 * 1024;

final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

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

String? _checkText(String text, String ifEmpty, int max) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return ifEmpty;
  return trimmed.length > max ? 'Please use at most $max characters' : null;
}
