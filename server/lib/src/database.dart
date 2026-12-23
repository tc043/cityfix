import 'package:sqlite3/sqlite3.dart';

/// Each entry takes the database one version further. Never change one that is on `main`: add
/// another, or the files that people have are left behind.
const _versions = [
  '''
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
  CREATE INDEX reports_by_place ON reports (latitude, longitude);

  CREATE TABLE votes (
    report_id TEXT NOT NULL REFERENCES reports ON DELETE CASCADE,
    user_id TEXT NOT NULL REFERENCES users ON DELETE CASCADE,
    PRIMARY KEY (report_id, user_id)
  ) STRICT, WITHOUT ROWID;
  CREATE INDEX votes_by_user ON votes (user_id);

  CREATE TABLE comments (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    report_id TEXT NOT NULL REFERENCES reports ON DELETE CASCADE,
    user_id TEXT NOT NULL REFERENCES users ON DELETE CASCADE,
    text TEXT NOT NULL,
    created_at INTEGER NOT NULL
  ) STRICT;
  CREATE INDEX comments_by_report ON comments (report_id, id);
  CREATE INDEX comments_by_user ON comments (user_id);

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
Database openDatabase([String? path]) {
  final db = path == null ? sqlite3.openInMemory() : sqlite3.open(path);
  try {
    // The command line may change something while the server runs.
    db.execute('PRAGMA busy_timeout = 5000');
    db.execute('PRAGMA journal_mode = WAL');
    db.execute('PRAGMA foreign_keys = ON');
    final version = db.userVersion;
    if (version > _versions.length) {
      throw StateError('A newer CityFix wrote $path. Please update the server.');
    }
    for (var next = version; next < _versions.length; next++) {
      db.transaction(() {
        db.execute(_versions[next]);
        db.userVersion = next + 1;
      });
    }
    return db;
  } catch (_) {
    db.close();
    rethrow;
  }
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
      execute('ROLLBACK');
      rethrow;
    }
  }

  /// The first row, or null.
  Row? first(String sql, [List<Object?> values = const []]) {
    final rows = select(sql, values);
    return rows.isEmpty ? null : rows.first;
  }
}
