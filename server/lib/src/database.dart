import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import 'errors.dart';

/// Tells the files of CityFix from those of other programs. It is "City" in ASCII.
const _application = 0x43697479;

/// Each entry takes the database one version further. Never change one that is on `main`: add
/// another, or the files that people have are left behind. Only tests use this from outside.
const versions = [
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
  '''
  -- Why somebody can't log in, and since when.
  ALTER TABLE users ADD COLUMN suspended TEXT;
  ALTER TABLE users ADD COLUMN suspended_at INTEGER
    CHECK ((suspended_at IS NULL) = (suspended IS NULL));
  CREATE INDEX users_by_suspended ON users (suspended_at) WHERE suspended IS NOT NULL;

  -- Somebody can now remove themselves with all that they wrote, or be blocked.
  CREATE INDEX comments_by_user ON comments (user_id);
  CREATE INDEX votes_by_user ON votes (user_id);
  -- As before, and with whose it is, or each would have to be looked up for who has blocked somebody.
  DROP INDEX reports_by_place;
  CREATE INDEX reports_by_place ON reports (latitude, longitude, status, created_at, id, user_id);
  DROP INDEX comments_by_report;
  CREATE INDEX comments_by_report ON comments (report_id, id, user_id);

  -- What staff did to a report.
  CREATE TABLE changes (
    id INTEGER PRIMARY KEY,
    report_id TEXT NOT NULL REFERENCES reports ON DELETE CASCADE,
    status TEXT NOT NULL CHECK (status IN ('pending', 'in_progress', 'resolved', 'rejected')),
    note TEXT,
    user_id TEXT REFERENCES users ON DELETE SET NULL,
    created_at INTEGER NOT NULL
  ) STRICT;
  CREATE INDEX changes_by_report ON changes (report_id, id);
  CREATE INDEX changes_by_user ON changes (user_id) WHERE user_id IS NOT NULL;

  CREATE TABLE blocks (
    user_id TEXT NOT NULL REFERENCES users ON DELETE CASCADE,
    blocked_id TEXT NOT NULL REFERENCES users ON DELETE CASCADE,
    PRIMARY KEY (user_id, blocked_id)
  ) STRICT, WITHOUT ROWID;
  CREATE INDEX blocks_by_blocked ON blocks (blocked_id);

  -- What people tell the staff about a report, or about a comment on it.
  CREATE TABLE flags (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id TEXT NOT NULL REFERENCES users ON DELETE CASCADE,
    report_id TEXT NOT NULL REFERENCES reports ON DELETE CASCADE,
    comment_id INTEGER REFERENCES comments ON DELETE CASCADE,
    reason TEXT NOT NULL CHECK (reason IN ('spam', 'offensive', 'private', 'wrong', 'other')),
    note TEXT,
    created_at INTEGER NOT NULL
  ) STRICT;
  -- One for each user and thing. For SQL, no comment is not the same as no comment.
  CREATE UNIQUE INDEX flags_by_user ON flags (user_id, report_id, ifnull(comment_id, 0));
  CREATE INDEX flags_by_report ON flags (report_id, comment_id, id);
  CREATE INDEX flags_by_comment ON flags (comment_id) WHERE comment_id IS NOT NULL;

  -- What somebody is told about what they wrote. Now also that it was removed: then `text` has it.
  CREATE TABLE new_notices (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id TEXT NOT NULL REFERENCES users ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('status', 'comment', 'reportRemoved', 'commentRemoved')),
    report_id TEXT REFERENCES reports ON DELETE SET NULL,
    status TEXT,
    comment_id INTEGER REFERENCES comments ON DELETE CASCADE,
    text TEXT,
    note TEXT,
    created_at INTEGER NOT NULL,
    read INTEGER NOT NULL DEFAULT 0,
    CHECK ((kind = 'status') = (status IS NOT NULL)),
    CHECK ((kind = 'comment') = (comment_id IS NOT NULL)),
    CHECK ((kind IN ('reportRemoved', 'commentRemoved')) = (text IS NOT NULL))
  ) STRICT;
  INSERT INTO new_notices (id, user_id, kind, report_id, status, comment_id, created_at, read)
    SELECT id, user_id, iif(status IS NULL, 'comment', 'status'), report_id, status, comment_id,
      created_at, read
    FROM notices;
  -- No ID comes a second time, also if the last notices are gone.
  DELETE FROM sqlite_sequence WHERE name = 'new_notices';
  INSERT INTO sqlite_sequence SELECT 'new_notices', seq FROM sqlite_sequence WHERE name = 'notices';
  -- What is known of the changes until now.
  INSERT INTO changes (report_id, status, created_at)
    SELECT report_id, status, created_at FROM notices WHERE status IS NOT NULL ORDER BY id;
  DROP TABLE notices;
  ALTER TABLE new_notices RENAME TO notices;
  CREATE INDEX notices_by_user ON notices (user_id, id);
  CREATE INDEX notices_by_report ON notices (report_id);
  CREATE INDEX notices_by_comment ON notices (comment_id);
  -- What was removed with its reason stays. The rest is only about the report.
  CREATE TRIGGER report_goes BEFORE DELETE ON reports BEGIN
    DELETE FROM notices WHERE report_id = old.id AND kind != 'commentRemoved';
  END;

  -- Staff see everything, everyone sees what they write, and they can't be suspended.
  CREATE TRIGGER became_staff AFTER UPDATE OF role ON users WHEN new.role != 'user' BEGIN
    DELETE FROM blocks WHERE user_id = new.id;
    DELETE FROM blocks WHERE blocked_id = new.id;
    UPDATE users SET suspended = NULL, suspended_at = NULL WHERE id = new.id;
  END;

  -- Nobody votes for their own report any more.
  DELETE FROM votes WHERE user_id = (SELECT user_id FROM reports WHERE id = votes.report_id);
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
    // Or what is removed can still be read in the file, and in each backup of it.
    db.execute('PRAGMA secure_delete = ON');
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
  if (db.userVersion > versions.length) {
    throw Problem('A newer CityFix has used $path. Please update this one.');
  }
  db.execute('PRAGMA journal_mode = WAL');
  if (db.userVersion == versions.length) return;
  // Two programs may open a new file at the same moment, so look again when the other is done.
  db.transaction(() {
    for (var version = db.userVersion; version < versions.length; version++) {
      db.execute(versions[version]);
      db.userVersion = version + 1;
    }
  });
}

extension Transactions on Database {
  /// Empties the log beside the file, where what was removed just now can still be read.
  void emptyLog() => execute('PRAGMA wal_checkpoint(TRUNCATE)');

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
