import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import 'errors.dart';

/// Tells the files of CityFix from those of other programs. It is "City" in ASCII.
const _application = 0x43697479;

/// Each entry takes the database one version further. Never change one that is on `main`: add
/// another, or the files that people have are left behind.
const _versions = [
  '''
  PRAGMA application_id = $_application;

  CREATE TABLE photos (
    id TEXT PRIMARY KEY,
    type TEXT NOT NULL,
    bytes BLOB NOT NULL
  ) STRICT;

  CREATE TABLE users (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    email TEXT NOT NULL UNIQUE COLLATE NOCASE,
    password TEXT NOT NULL,
    role TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'moderator', 'admin')),
    avatar TEXT REFERENCES photos ON DELETE SET NULL,
    created_at INTEGER NOT NULL
  ) STRICT;
  CREATE INDEX users_by_avatar ON users (avatar) WHERE avatar IS NOT NULL;

  CREATE TABLE sessions (
    token TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users ON DELETE CASCADE,
    used_at INTEGER NOT NULL
  ) STRICT;
  CREATE INDEX sessions_by_user ON sessions (user_id);

  CREATE TABLE reports (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users ON DELETE CASCADE,
    description TEXT NOT NULL,
    latitude REAL NOT NULL CHECK (latitude BETWEEN -90 AND 90),
    longitude REAL NOT NULL CHECK (longitude BETWEEN -180 AND 180),
    address TEXT,
    status TEXT NOT NULL DEFAULT 'pending'
      CHECK (status IN ('pending', 'in_progress', 'resolved', 'rejected')),
    photo TEXT REFERENCES photos ON DELETE SET NULL,
    created_at INTEGER NOT NULL,
    resolved_at INTEGER,
    votes INTEGER NOT NULL DEFAULT 0,
    comments INTEGER NOT NULL DEFAULT 0,
    CHECK ((resolved_at IS NOT NULL) = (status = 'resolved'))
  ) STRICT;
  CREATE INDEX reports_by_time ON reports (created_at, id);
  CREATE INDEX reports_by_votes ON reports (votes, created_at, id);
  CREATE INDEX reports_by_user ON reports (user_id, created_at, id);
  CREATE INDEX reports_by_resolved ON reports (resolved_at) WHERE resolved_at IS NOT NULL;
  CREATE INDEX reports_by_status ON reports (status, created_at, id);
  CREATE INDEX reports_by_status_and_votes ON reports (status, votes, created_at, id);
  -- With all that a pin needs, or each would have to be looked up.
  CREATE INDEX reports_by_place ON reports (latitude, longitude, status, created_at, id);
  CREATE INDEX reports_by_photo ON reports (photo) WHERE photo IS NOT NULL;

  CREATE TABLE votes (
    report_id TEXT NOT NULL REFERENCES reports ON DELETE CASCADE,
    user_id TEXT NOT NULL REFERENCES users ON DELETE CASCADE,
    PRIMARY KEY (report_id, user_id)
  ) STRICT, WITHOUT ROWID;

  CREATE TABLE comments (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    report_id TEXT NOT NULL REFERENCES reports ON DELETE CASCADE,
    user_id TEXT NOT NULL REFERENCES users ON DELETE CASCADE,
    text TEXT NOT NULL,
    created_at INTEGER NOT NULL
  ) STRICT;
  CREATE INDEX comments_by_report ON comments (report_id, id);

  -- What the author of a report is told: it has a new status, or a comment.
  CREATE TABLE notices (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id TEXT NOT NULL REFERENCES users ON DELETE CASCADE,
    report_id TEXT NOT NULL REFERENCES reports ON DELETE CASCADE,
    status TEXT,
    comment_id INTEGER REFERENCES comments ON DELETE CASCADE,
    created_at INTEGER NOT NULL,
    read INTEGER NOT NULL DEFAULT 0,
    CHECK ((status IS NULL) != (comment_id IS NULL))
  ) STRICT;
  CREATE INDEX notices_by_user ON notices (user_id, id);
  CREATE INDEX notices_by_report ON notices (report_id);
  CREATE INDEX notices_by_comment ON notices (comment_id);

  -- The counts are kept with the report, so that a list need not count.
  CREATE TRIGGER vote_added AFTER INSERT ON votes BEGIN
    UPDATE reports SET votes = votes + 1 WHERE id = new.report_id;
  END;
  CREATE TRIGGER vote_removed AFTER DELETE ON votes BEGIN
    UPDATE reports SET votes = votes - 1 WHERE id = old.report_id;
  END;
  CREATE TRIGGER comment_added AFTER INSERT ON comments BEGIN
    UPDATE reports SET comments = comments + 1 WHERE id = new.report_id;
  END;
  CREATE TRIGGER comment_removed AFTER DELETE ON comments BEGIN
    UPDATE reports SET comments = comments - 1 WHERE id = old.report_id;
  END;

  -- A photo goes with what it belongs to.
  CREATE TRIGGER report_removed AFTER DELETE ON reports WHEN old.photo IS NOT NULL BEGIN
    DELETE FROM photos WHERE id = old.photo;
  END;
  CREATE TRIGGER avatar_changed AFTER UPDATE OF avatar ON users
    WHEN old.avatar IS NOT NULL AND old.avatar IS NOT new.avatar BEGIN
    DELETE FROM photos WHERE id = old.avatar;
  END;
  CREATE TRIGGER user_removed AFTER DELETE ON users WHEN old.avatar IS NOT NULL BEGIN
    DELETE FROM photos WHERE id = old.avatar;
  END;
  ''',
];

/// Opens the file at [path], or a database in memory without one, and brings it up to date.
Database openDatabase([String? path]) => _open(path, update: true);

/// Opens the file at [path], and leaves an old one as it is.
Database openAsItIs(String path) => _open(path, update: false);

/// Makes an empty file at [path] that only this user can read, if there is none. SQLite takes it for
/// a new database, and gives the files beside it the same rights.
void makePrivateFile(String path) {
  final file = File(path);
  if (file.existsSync()) return;
  try {
    file.createSync();
    if (!Platform.isWindows) Process.runSync('chmod', ['600', '--', path]);
  } on IOException {
    // If there can be no file, SQLite says why. If there is no chmod, the folder has to do.
  }
}

Database _open(String? path, {required bool update}) {
  Database? db;
  try {
    if (update && path != null) makePrivateFile(path);
    db = path == null ? sqlite3.openInMemory() : sqlite3.open(path);
    // The command line may change something while the server runs.
    db.execute('PRAGMA busy_timeout = 5000');
    db.execute('PRAGMA foreign_keys = ON');
    // Nothing is changed in a file before it is clear whose it is. First the tables, then the number:
    // another CityFix may be making both right now.
    if (db.first('SELECT 1 FROM sqlite_schema') != null &&
        db.first('PRAGMA application_id')!.values.single != _application) {
      throw Problem('$path belongs to another program.');
    }
    if (update) _update(db, path);
    return db;
  } on SqliteException catch (error) {
    db?.close();
    throw Problem(switch (error.resultCode) {
      SqlError.SQLITE_CANTOPEN => "Can't open $path. Is its folder there, and may you write in it?",
      SqlError.SQLITE_NOTADB => '$path is not a database.',
      SqlError.SQLITE_READONLY => "Can't write to $path.",
      _ => "Can't open $path: ${error.message}",
    });
  } on Problem {
    db?.close();
    rethrow;
  }
}

void _update(Database db, String? path) {
  if (db.userVersion > _versions.length) {
    throw Problem('A newer CityFix has used $path. Please update this one.');
  }
  db.execute('PRAGMA journal_mode = WAL');
  if (db.userVersion == _versions.length) return;
  // Two programs may open a new file at the same moment, so look again when the other is done.
  db.transaction(() {
    for (var version = db.userVersion; version < _versions.length; version++) {
      db.execute(_versions[version]);
      db.userVersion = version + 1;
    }
  });
}

extension Transactions on Database {
  /// Does all of [change], or nothing if it throws.
  T transaction<T>(T Function() change) {
    execute('BEGIN IMMEDIATE');
    try {
      final result = change();
      execute('COMMIT');
      return result;
    } catch (_) {
      // When the disk is full, SQLite has done this already.
      if (!autocommit) execute('ROLLBACK');
      rethrow;
    }
  }

  /// The first row, or null.
  Row? first(String sql, [List<Object?> values = const []]) {
    final rows = select(sql, values);
    return rows.isEmpty ? null : rows.first;
  }
}
