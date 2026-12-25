import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:sqlite3/sqlite3.dart';

import 'accounts.dart';
import 'database.dart';
import 'errors.dart';
import 'photos.dart';
import 'reports.dart';

/// What people and staff do about bad posts and whoever writes them.
class Moderation {
  Moderation(this.db, this.accounts, this.reports, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final Database db;
  final Accounts accounts;
  final Reports reports;
  final DateTime Function() _now;

  static const pageLength = 20;

  // -------------------------------------------------------------- flags

  /// Tells the staff about a report, or about a comment on it.
  void flag(
    Account user,
    String reportId, {
    int? comment,
    required FlagReason reason,
    String? note,
  }) {
    reports.one(user, reportId, withChanges: false);
    if (comment != null) reports.comment(user, reportId, comment);
    final said = reasonIn(note, field: 'note', needed: reason == FlagReason.other);
    db.execute(
      '''
      INSERT OR REPLACE INTO flags (user_id, report_id, comment_id, reason, note, created_at)
      VALUES (?, ?, ?, ?, ?, ?)
      ''',
      [user.id, reportId, comment, reason.name, said, _now().millisecondsSinceEpoch],
    );
  }

  /// What was flagged, the last one first.
  Page<Flagged> flagged(Account user, {String? after}) {
    if (!user.role.isStaff) throw Refused.notAllowed();
    final before = after == null ? 1 << 62 : int.tryParse(after);
    if (before == null) throw Refused.wrong('No such page');
    // The last flag of each thing stands for all of them.
    final rows = db.select(
      '''
      SELECT id, report_id, comment_id, created_at FROM flags f
      WHERE id < ? AND NOT EXISTS (
        SELECT 1 FROM flags g
        WHERE g.report_id = f.report_id AND g.comment_id IS f.comment_id AND g.id > f.id
      )
      ORDER BY id DESC LIMIT ${pageLength + 1}
      ''',
      [before],
    );
    return Page([
      for (final row in rows.take(pageLength)) _flagged(user, row),
    ], rows.length > pageLength ? '${rows[pageLength - 1]['id']}' : null);
  }

  Flagged _flagged(Account user, Row last) {
    final (report, comment) = (last['report_id'] as String, last['comment_id'] as int?);
    final reasons = <FlagReason, int>{};
    final notes = <String>[];
    for (final row in db.select(
      'SELECT reason, note FROM flags WHERE report_id = ? AND comment_id IS ? ORDER BY id DESC',
      [report, comment],
    )) {
      reasons.update(FlagReason.parse(row['reason']), (n) => n + 1, ifAbsent: () => 1);
      if (row['note'] case final String note) notes.add(note);
    }
    return Flagged(
      report: reports.one(user, report, withChanges: false),
      comment: comment == null ? null : reports.comment(user, report, comment),
      reasons: reasons,
      notes: notes,
      at: DateTime.fromMillisecondsSinceEpoch(last['created_at'] as int),
    );
  }

  /// How many reports and comments are flagged.
  int countFlagged() =>
      db.first(
            "SELECT count(DISTINCT report_id || ' ' || ifnull(comment_id, '')) AS n FROM flags",
          )!['n']
          as int;

  /// Nothing is wrong with this report, or with this comment on it.
  void dismiss(Account user, String reportId, {int? comment}) {
    if (!user.role.isStaff) throw Refused.notAllowed();
    db.execute('DELETE FROM flags WHERE report_id = ? AND comment_id IS ?', [reportId, comment]);
  }

  // -------------------------------------------------------------- blocks

  List<Person> blocked(Account user) => [
    for (final row in db.select(
      '''
      SELECT u.id, u.name, u.avatar FROM blocks b JOIN users u ON u.id = b.blocked_id
      WHERE b.user_id = ? ORDER BY u.name COLLATE NOCASE, u.id
      ''',
      [user.id],
    ))
      Person(
        id: row['id'] as String,
        name: row['name'] as String,
        avatar: photoPath(row['avatar']),
      ),
  ];

  void block(Account user, String id) {
    if (user.role.isStaff) throw Refused(403, (t) => t.staffCantBlock);
    if (id == user.id) throw Refused.wrong('Nobody can block themselves');
    if (_account(id).role.isStaff) throw Refused(403, (t) => t.cantBlockStaff);
    db.execute('INSERT OR IGNORE INTO blocks (user_id, blocked_id) VALUES (?, ?)', [user.id, id]);
  }

  void unblock(Account user, String id) =>
      db.execute('DELETE FROM blocks WHERE user_id = ? AND blocked_id = ?', [user.id, id]);

  Account _account(String id) => accounts.account(id) ?? (throw Refused(404, (t) => t.personGone));

  // -------------------------------------------------------------- suspended

  /// Who can't log in, the last one first.
  List<PersonDetails> suspended(Account user) {
    _onlyAdmins(user);
    return [
      for (final row in db.select(
        'SELECT id FROM users WHERE suspended IS NOT NULL ORDER BY suspended_at DESC',
      ))
        person(user, row['id'] as String),
    ];
  }

  PersonDetails person(Account user, String id) {
    _onlyAdmins(user);
    final account = _account(id);
    final row = db.first(
      '''
      SELECT suspended, (SELECT count(*) FROM reports WHERE user_id = ?1) AS reports,
        (SELECT count(*) FROM comments WHERE user_id = ?1) AS comments
      FROM users WHERE id = ?1
      ''',
      [id],
    )!;
    return PersonDetails(
      account: account,
      reports: row['reports'] as int,
      comments: row['comments'] as int,
      suspended: row['suspended'] as String?,
    );
  }

  /// Logs somebody out everywhere and keeps them out. Their votes and flags go, and with [removeAll]
  /// also their reports and comments.
  PersonDetails suspend(Account user, String id, {String? reason, bool removeAll = false}) {
    _onlyAdmins(user);
    if (_account(id).role.isStaff) throw Refused(403, (t) => t.cantSuspendStaff);
    final why = reasonIn(reason, field: 'reason', needed: true);
    db.transaction(() {
      db.execute('UPDATE users SET suspended = ?, suspended_at = ? WHERE id = ?', [
        why,
        _now().millisecondsSinceEpoch,
        id,
      ]);
      for (final table in [
        ...['sessions', 'votes', 'flags'],
        if (removeAll) ...['comments', 'reports'],
      ]) {
        db.execute('DELETE FROM $table WHERE user_id = ?', [id]);
      }
    });
    if (removeAll) db.emptyLog();
    return person(user, id);
  }

  PersonDetails unsuspend(Account user, String id) {
    _onlyAdmins(user);
    db.execute('UPDATE users SET suspended = NULL, suspended_at = NULL WHERE id = ?', [id]);
    return person(user, id);
  }

  static void _onlyAdmins(Account user) {
    if (user.role != Role.admin) throw Refused.notAllowed();
  }
}
