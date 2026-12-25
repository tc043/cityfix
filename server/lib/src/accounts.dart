import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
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

/// Hashes and checks passwords. That is slow on purpose, so it is done beside the server, and only
/// a few at a time: the others wait.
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

  Future<bool> check(String password, String hash) async {
    // Nobody has such a password, and bcrypt can't take it.
    if (utf8.encode(password).length > maxPasswordBytes) return false;
    return _run(() => BCrypt.checkpw(password, hash));
  }

  /// What to compare with if there is no such user, so that this takes as long. No password fits.
  String get nobody => '\$2a\$${'$rounds'.padLeft(2, '0')}\$${'x' * 53}';

  // One processor is left for everything else.
  static final _most = max(1, Platform.numberOfProcessors - 1);
  static var _running = 0;
  static final _waiting = Queue<Completer<void>>();

  Future<T> _run<T>(T Function() work) async {
    if (!beside) return work();
    if (_running < _most) {
      _running++;
    } else {
      // Whoever comes after these would give up before it is their turn.
      if (_waiting.length >= _most * 10) throw Refused.busy();
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    try {
      return await Isolate.run(work);
    } finally {
      if (_waiting.isEmpty) {
        _running--;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }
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

  /// On how many devices a user can be logged in. One more logs out the one that was not used for
  /// the longest time.
  static const maxSessions = 20;

  static final _wrongLogin = Refused(403, (t) => t.wrongLogin);

  Future<(String token, Account)> register(String name, String email, String password) async {
    final problem = switch ((checkName(name), checkEmail(email), checkPassword(password))) {
      (final message?, _, _) => Refused.invalid(message, field: 'name'),
      (_, final message?, _) => Refused.invalid(message, field: 'email'),
      (_, _, final message?) => Refused.invalid(message, field: 'password'),
      _ => null,
    };
    if (problem != null) throw problem;
    final hash = await passwords.hash(password);
    final id = randomId();
    try {
      return db.transaction<(String, Account)>(() {
        db.execute(
          'INSERT INTO users (id, name, email, password, created_at) VALUES (?, ?, ?, ?, ?)',
          [id, _oneLine(name), email.trim(), hash, _now().millisecondsSinceEpoch],
        );
        return (_start(id), account(id)!);
      });
    } on SqliteException catch (error) {
      if (error.extendedResultCode != SqlExtendedError.SQLITE_CONSTRAINT_UNIQUE) rethrow;
      throw Refused(409, (t) => t.emailTaken, field: 'email');
    }
  }

  /// Who is suspended is told why, and how to reach whoever runs the server: [contact].
  Future<(String token, Account)> login(String email, String password, {String? contact}) async {
    final row = db.first('SELECT id, password FROM users WHERE email = ?', [email.trim()]);
    final hash = row?['password'] as String? ?? passwords.nobody;
    if (!await passwords.check(password, hash) || row == null) throw _wrongLogin;
    final id = row['id'] as String;
    return db.transaction(() {
      // While that took its time, the password may have changed.
      if (_hashOf(id) != hash) throw _wrongLogin;
      final why = db.first('SELECT suspended FROM users WHERE id = ?', [id])!['suspended'];
      if (why is String) throw Refused(403, (t) => t.suspended(why, contact));
      return (_start(id), account(id)!);
    });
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
    if (now.difference(usedAt) > sessionLength) return null; // The next login removes it.
    // Once in an hour is enough.
    if (now.difference(usedAt) > const Duration(hours: 1)) {
      try {
        db.execute('UPDATE sessions SET used_at = ? WHERE token = ?', [
          now.millisecondsSinceEpoch,
          _digest(token),
        ]);
      } on SqliteException {
        // The disk may be full. That is no reason to keep people from reading.
      }
    }
    return account(row['user_id'] as String);
  }

  void logout(String token) => db.execute('DELETE FROM sessions WHERE token = ?', [_digest(token)]);

  void rename(String id, String name) {
    final problem = checkName(name);
    if (problem != null) throw Refused.invalid(problem, field: 'name');
    db.execute('UPDATE users SET name = ? WHERE id = ?', [_oneLine(name), id]);
  }

  void setAvatar(String id, String? photo) => db.transaction(() {
    final avatar = photo == null ? null : addPhoto(db, photo);
    db.execute('UPDATE users SET avatar = ? WHERE id = ?', [avatar, id]);
  });

  static String _oneLine(String name) => name.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Changes the password and logs out every device but the one with [token].
  Future<void> changePassword(String id, String current, String password, String token) async {
    checkNew(password);
    final wrong = Refused.invalid((t) => t.wrongPassword, field: 'current');
    final old = _hashOf(id);
    if (old == null || !await passwords.check(current, old)) throw wrong;
    final hash = await passwords.hash(password);
    db.transaction(() {
      // Meanwhile, the password may have changed, and that logs this device out too.
      if (withToken(token) == null) throw Refused.loggedOut();
      if (_hashOf(id) != old) throw wrong;
      _setHash(id, hash, keep: token);
    });
  }

  /// Sets a password without asking for the old one, and logs out every device.
  Future<void> setPassword(String id, String password) async {
    checkNew(password);
    final hash = await passwords.hash(password);
    db.transaction(() => _setHash(id, hash));
  }

  /// Removes the user with this [token], if the password is theirs.
  Future<void> removeWith(String id, String password, String token) async {
    final wrong = Refused.invalid((t) => t.wrongPassword, field: 'password');
    final hash = _hashOf(id);
    if (hash == null || !await passwords.check(password, hash)) throw wrong;
    db.transaction(() {
      // As when changing it.
      if (withToken(token) == null) throw Refused.loggedOut();
      if (_hashOf(id) != hash) throw wrong;
      _remove(id);
    });
    db.emptyLog();
  }

  /// Removes somebody with all that they wrote.
  void remove(String id) {
    _remove(id);
    db.emptyLog();
  }

  /// The database knows what they wrote.
  void _remove(String id) => db.execute('DELETE FROM users WHERE id = ?', [id]);

  /// Refuses a [password] that nobody can have.
  static void checkNew(String password) {
    if (checkPassword(password) case final problem?) {
      throw Refused.invalid(problem, field: 'password');
    }
  }

  String? _hashOf(String id) =>
      db.first('SELECT password FROM users WHERE id = ?', [id])?['password'] as String?;

  void _setHash(String id, String hash, {String? keep}) {
    db.execute('UPDATE users SET password = ? WHERE id = ?', [hash, id]);
    db.execute('DELETE FROM sessions WHERE user_id = ? AND token IS NOT ?', [
      id,
      keep == null ? null : _digest(keep),
    ]);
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
    db.execute(
      '''
      DELETE FROM sessions WHERE token IN (
        SELECT token FROM sessions WHERE user_id = ? ORDER BY used_at DESC LIMIT -1 OFFSET ?
      )
      ''',
      [userId, maxSessions],
    );
    return token;
  }

  /// Someone who reads the database can't log in with what is there.
  static String _digest(String token) => sha256.convert(utf8.encode(token)).toString();
}
