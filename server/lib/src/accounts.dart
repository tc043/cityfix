import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:bcrypt/bcrypt.dart';
import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import 'database.dart';
import 'errors.dart';
import 'photos.dart';

final _random = Random.secure();

/// A name that nobody can guess.
String randomId([int bytes = 16]) =>
    base64Url.encode([for (var i = 0; i < bytes; i++) _random.nextInt(256)]).replaceAll('=', '');

/// Hashes and checks passwords. That is slow on purpose, so it is done beside the server.
class Passwords {
  const Passwords({this.rounds = 12, this.beside = true});

  /// Quick and not safe.
  const Passwords.forTests() : this(rounds: 4, beside: false);

  final int rounds;
  final bool beside;

  Future<String> hash(String password) {
    final rounds = this.rounds;
    return _run(() => BCrypt.hashpw(password, BCrypt.gensalt(logRounds: rounds)));
  }

  Future<bool> check(String password, String hash) => _run(() => BCrypt.checkpw(password, hash));

  Future<T> _run<T>(T Function() work) async => beside ? await Isolate.run(work) : work();
}

/// The users, and who is logged in.
class Accounts {
  Accounts(this.db, {this.passwords = const Passwords(), DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final Database db;
  final Passwords passwords;
  final DateTime Function() _now;

  /// Someone who does not come back for so long has to log in again.
  static const sessionLength = Duration(days: 90);

  /// What to compare with if there is no such user, so that this takes as long.
  late final Future<String> _nobody = passwords.hash(randomId());

  Future<(String token, Account)> register(String name, String email, String password) async {
    final problem = switch ((checkName(name), checkEmail(email), checkPassword(password))) {
      (final String message, _, _) => Refused.invalid(message, field: 'name'),
      (_, final String message, _) => Refused.invalid(message, field: 'email'),
      (_, _, final String message) => Refused.invalid(message, field: 'password'),
      _ => null,
    };
    if (problem != null) throw problem;
    final hash = await passwords.hash(password);
    final id = randomId();
    try {
      db.execute(
        'INSERT INTO users (id, name, email, password, created_at) VALUES (?, ?, ?, ?, ?)',
        [id, name.trim(), email.trim(), hash, _now().millisecondsSinceEpoch],
      );
    } on SqliteException catch (error) {
      if (error.extendedResultCode != SqlExtendedError.SQLITE_CONSTRAINT_UNIQUE) rethrow;
      throw const Refused(409, 'There is an account with this email already', field: 'email');
    }
    return (_start(id), account(id)!);
  }

  Future<(String token, Account)> login(String email, String password) async {
    final row = db.first('SELECT id, password FROM users WHERE email = ?', [email.trim()]);
    final right = await passwords.check(password, row?['password'] as String? ?? await _nobody);
    if (row == null || !right) throw const Refused(403, 'The email or password is wrong');
    final id = row['id'] as String;
    return (_start(id), account(id)!);
  }

  Account? account(String id) {
    final row = db.first('SELECT * FROM users WHERE id = ?', [id]);
    return row == null
        ? null
        : Account(
            id: id,
            name: row['name'] as String,
            avatar: photoPath(row['avatar']),
            email: row['email'] as String,
            role: Role.parse(row['role']),
            createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
          );
  }

  /// Who has this token, if they are still logged in.
  Account? withToken(String token) {
    final now = _now();
    final row = db.first('SELECT user_id, used_at FROM sessions WHERE token = ?', [_digest(token)]);
    if (row == null) return null;
    final usedAt = DateTime.fromMillisecondsSinceEpoch(row['used_at'] as int);
    if (now.difference(usedAt) > sessionLength) {
      logout(token);
      return null;
    }
    // Once in an hour is enough.
    if (now.difference(usedAt) > const Duration(hours: 1)) {
      db.execute('UPDATE sessions SET used_at = ? WHERE token = ?', [
        now.millisecondsSinceEpoch,
        _digest(token),
      ]);
    }
    return account(row['user_id'] as String);
  }

  void logout(String token) => db.execute('DELETE FROM sessions WHERE token = ?', [_digest(token)]);

  void rename(String id, String name) {
    final problem = checkName(name);
    if (problem != null) throw Refused.invalid(problem, field: 'name');
    db.execute('UPDATE users SET name = ? WHERE id = ?', [name.trim(), id]);
  }

  void setAvatar(String id, String? photo) => db.transaction(() {
    final avatar = photo == null ? null : addPhoto(db, photo);
    db.execute('UPDATE users SET avatar = ? WHERE id = ?', [avatar, id]);
  });

  /// Changes the password and logs out every device but the one with [token].
  Future<void> changePassword(String id, String current, String password, String token) async {
    final hash = db.first('SELECT password FROM users WHERE id = ?', [id])!['password'] as String;
    if (!await passwords.check(current, hash)) {
      throw const Refused.invalid('This is not your password', field: 'current');
    }
    await setPassword(id, password, keep: token);
  }

  /// Sets a password without asking for the old one, and logs out every device but the one
  /// with the token [keep].
  Future<void> setPassword(String id, String password, {String? keep}) async {
    final problem = checkPassword(password);
    if (problem != null) throw Refused.invalid(problem, field: 'password');
    final hash = await passwords.hash(password);
    db.transaction(() {
      db.execute('UPDATE users SET password = ? WHERE id = ?', [hash, id]);
      db.execute('DELETE FROM sessions WHERE user_id = ? AND token IS NOT ?', [
        id,
        keep == null ? null : _digest(keep),
      ]);
    });
  }

  String _start(String userId) {
    final token = randomId(32);
    final now = _now();
    db.execute('DELETE FROM sessions WHERE used_at < ?', [
      now.subtract(sessionLength).millisecondsSinceEpoch,
    ]);
    db.execute('INSERT INTO sessions (token, user_id, used_at) VALUES (?, ?, ?)', [
      _digest(token),
      userId,
      now.millisecondsSinceEpoch,
    ]);
    return token;
  }

  /// Someone who reads the database can't log in with what is there.
  static String _digest(String token) => sha256.convert(utf8.encode(token)).toString();
}
