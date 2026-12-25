import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:sqlite3/sqlite3.dart';

import 'database.dart';
import 'errors.dart';
import 'photos.dart';

/// The reports, and what people do with them.
class Reports {
  Reports(this.db, {DateTime Function()? now, this.area}) : _now = now ?? DateTime.now;

  final Database db;

  /// Where reports can be, or null for everywhere.
  final Area? area;
  final DateTime Function() _now;

  static const pageLength = 20;
  static const maxPins = 1000;
  static const maxNotices = 50;

  /// A report that waited on a phone for longer than this counts from when it arrives.
  static const longestWait = Duration(days: 30);

  /// How long after registering somebody can vote. Or whoever makes many accounts could use them at
  /// once.
  static const voteAfter = Duration(days: 1);

  /// The same words from the same user within this time are the same comment, sent once more.
  static const _sameComment = Duration(minutes: 10);

  static final _id = RegExp(r'^[A-Za-z0-9_-]{16,64}$');

  /// The number of comments is without those of people whom the user has blocked. Most have blocked
  /// nobody, and then nothing is counted.
  static const _select = '''
    SELECT r.*, u.name AS author, u.avatar, u.role,
      EXISTS (SELECT 1 FROM votes v WHERE v.report_id = r.id AND v.user_id = ?1) AS voted,
      r.user_id = ?1 AS mine,
      r.comments - iif(r.comments > 0 AND EXISTS (SELECT 1 FROM blocks WHERE user_id = ?1), (
        SELECT count(*) FROM comments c
        CROSS JOIN blocks b ON b.user_id = ?1 AND b.blocked_id = c.user_id
        WHERE c.report_id = r.id
      ), 0) AS shown_comments
    FROM reports r JOIN users u ON u.id = r.user_id
  ''';

  /// Leaves out what [author] wrote, if the user has blocked them.
  static String _notBlocked(String author) =>
      'NOT EXISTS (SELECT 1 FROM blocks b WHERE b.user_id = ?1 AND b.blocked_id = $author)';

  Page<Report> list(
    Account user, {
    ReportStatus? status,
    ReportSort sort = ReportSort.newest,
    bool mine = false,
    String? after,
  }) {
    // Others have no rejected reports but their own.
    final own = mine || (status == ReportStatus.rejected && !user.role.isStaff);
    final byVotes = sort == ReportSort.votes;
    // Every page starts after the last report of the one before, so nothing comes twice when
    // others report meanwhile.
    final from = after == null ? const <Object>[] : _cursor(after).skip(byVotes ? 0 : 1).toList();
    final order = [if (byVotes) 'r.votes', 'r.created_at', 'r.id'];
    final conditions = [
      own ? 'r.user_id = ?1' : _notBlocked('r.user_id'),
      if (status != null) "r.status = '${status.code}'",
      if (status == null && !mine) "r.status != 'rejected'",
      if (after != null) '(${order.join(', ')}) < (${byVotes ? '?2, ?3, ?4' : '?2, ?3'})',
    ];
    final rows = db.select(
      '''
      $_select
      WHERE ${conditions.join(' AND ')}
      ORDER BY ${order.map((column) => '$column DESC').join(', ')}
      LIMIT ${pageLength + 1}
      ''',
      [user.id, ...from],
    );
    final reports = [for (final row in rows.take(pageLength)) _report(row)];
    final last = rows.length > pageLength ? rows[pageLength - 1] : null;
    return Page(
      reports,
      last == null ? null : '${last['votes']}.${last['created_at']}.${last['id']}',
    );
  }

  static List<Object> _cursor(String text) {
    if (text.split('.') case [final votes, final time, final id]) {
      if ((int.tryParse(votes), int.tryParse(time)) case (final int votes, final int time)) {
        return [votes, time, id];
      }
    }
    throw Refused.wrong('No such page');
  }

  /// The newest in this area with one of these statuses. Nobody gets the rejected ones here.
  List<ReportPin> pins(
    Account user,
    double south,
    double west,
    double north,
    double east, {
    Iterable<ReportStatus> status = ReportStatus.known,
  }) {
    // East of the date line, a map goes from 170 to -170.
    final between = west <= east
        ? 'longitude BETWEEN ?4 AND ?5'
        : '(longitude >= ?4 OR longitude <= ?5)';
    final codes = [
      for (final one in status)
        if (one != ReportStatus.rejected) "'${one.code}'",
    ];
    ResultSet from(String reports) => db.select(
      '''
      SELECT id, latitude, longitude, status FROM $reports
      WHERE latitude BETWEEN ?2 AND ?3 AND $between AND status IN (${codes.join(', ')})
        AND ${_notBlocked('r.user_id')}
      ORDER BY created_at DESC LIMIT $maxPins
      ''',
      [user.id, south, north, west, east],
    );
    // Of a whole city, there are enough among the newest. That is quicker than looking at all.
    var rows = from(
      '(SELECT * FROM reports ORDER BY created_at DESC, id DESC LIMIT ${maxPins * 3}) r',
    );
    // SQLite would like to go by the status, and that is slow for a small area.
    if (rows.length < maxPins) rows = from('reports r INDEXED BY reports_by_place');
    return [
      for (final row in rows)
        ReportPin(
          id: row['id'] as String,
          latitude: row['latitude'] as double,
          longitude: row['longitude'] as double,
          status: ReportStatus.parse(row['status']),
        ),
    ];
  }

  /// Everything that is about one report goes through here. A rejected one is only there for staff
  /// and for who reported it. One of somebody whom the user has blocked is there too: they got its ID
  /// from a notice or a link.
  Report one(Account user, String id, {bool withChanges = true}) {
    final row = db.first('$_select WHERE r.id = ?2', [user.id, id]);
    final report = row == null ? null : _report(row, withChanges ? _changes(user, id) : null);
    if (report == null ||
        (report.status == ReportStatus.rejected && !report.mine && !user.role.isStaff)) {
      throw Refused(404, (t) => t.reportGone);
    }
    return report;
  }

  List<StatusChange> _changes(Account user, String id) => [
    for (final row in db.select(
      '''
      SELECT c.status, c.note, c.created_at, u.name FROM changes c
      LEFT JOIN users u ON u.id = c.user_id WHERE c.report_id = ? ORDER BY c.id
      ''',
      [id],
    ))
      StatusChange(
        status: ReportStatus.parse(row['status']),
        note: row['note'] as String?,
        by: user.role.isStaff ? row['name'] as String? : null,
        at: _time(row['created_at']),
      ),
  ];

  /// Adds a report. If the user sent it before, it stays as it is.
  Report add(
    Account user,
    String id, {
    required String description,
    required double latitude,
    required double longitude,
    String? address,
    Duration waited = Duration.zero,
    String? photo,
  }) {
    if (!_id.hasMatch(id)) throw Refused.wrong('No such report');
    if (checkDescription(description) case final message?) {
      throw Refused.invalid(message, field: 'description');
    }
    if (checkPlace(latitude, longitude) case final message?) {
      throw Refused.invalid(message, field: 'place');
    }
    if (area case final area? when !area.contains(latitude, longitude)) {
      throw Refused.invalid((t) => t.outsideArea, field: 'place');
    }
    final now = _now();
    final time = waited.isNegative || waited > longestWait ? now : now.subtract(waited);
    // Nobody typed the address, so one that is too long is cut.
    final place = String.fromCharCodes((address?.trim() ?? '').runes.take(maxAddressLength));
    db.transaction(() {
      final before = db.first('SELECT user_id FROM reports WHERE id = ?', [id]);
      if (before != null) {
        if (before['user_id'] == user.id) return;
        throw Refused(409, (_) => 'There is another report with this ID');
      }
      db.execute(
        '''
        INSERT INTO reports (id, user_id, description, latitude, longitude, address, photo, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          id,
          user.id,
          description.trim(),
          latitude,
          longitude,
          place.isEmpty ? null : place,
          photo == null ? null : addPhoto(db, photo),
          time.millisecondsSinceEpoch,
        ],
      );
    });
    return one(user, id);
  }

  void remove(Account user, String id, {String? reason}) {
    final report = one(user, id);
    final why = _whyRemove(user, mine: report.mine, reason: reason);
    db.transaction(() {
      db.execute('DELETE FROM reports WHERE id = ?', [id]);
      if (!report.mine) {
        _tell(report.author.id, NoticeKind.reportRemoved, text: report.description, note: why);
      }
    });
  }

  /// Refuses if the user can't remove this, and gives what to tell its author.
  static String? _whyRemove(Account user, {required bool mine, String? reason}) {
    if (mine) return null;
    if (!user.role.isStaff) throw Refused.notAllowed();
    return reasonIn(reason, field: 'reason', needed: true);
  }

  Report setStatus(Account user, String id, ReportStatus status, {String? note}) {
    if (!user.role.isStaff) throw Refused.notAllowed();
    final report = one(user, id);
    final said = reasonIn(note, field: 'note', needed: status == ReportStatus.rejected);
    if (report.status == status) return report;
    final now = _now().millisecondsSinceEpoch;
    db.transaction(() {
      db.execute('UPDATE reports SET status = ?, resolved_at = ? WHERE id = ?', [
        status.code,
        status == ReportStatus.resolved ? now : null,
        id,
      ]);
      db.execute(
        'INSERT INTO changes (report_id, status, note, user_id, created_at) VALUES (?, ?, ?, ?, ?)',
        [id, status.code, said, user.id, now],
      );
      if (!report.mine) {
        _tell(report.author.id, NoticeKind.status, reportId: id, status: status, note: said);
      }
    });
    return one(user, id);
  }

  Report vote(Account user, String id, {required bool on}) {
    final report = one(user, id);
    if (report.voted == on) return report;
    if (on) {
      if (report.mine) throw Refused(403, (t) => t.ownVote);
      if (_now().difference(user.createdAt) < voteAfter) {
        throw Refused(403, (t) => t.voteTooSoon);
      }
    }
    db.execute(
      on
          ? 'INSERT INTO votes (report_id, user_id) VALUES (?, ?)'
          : 'DELETE FROM votes WHERE report_id = ? AND user_id = ?',
      [id, user.id],
    );
    return one(user, id);
  }

  // -------------------------------------------------------------- comments

  static const _selectComment = '''
    SELECT c.*, u.name, u.avatar, u.role, c.user_id = ?1 AS mine
    FROM comments c JOIN users u ON u.id = c.user_id
  ''';

  Page<Comment> comments(Account user, String reportId, {String? after}) {
    one(user, reportId);
    final before = after == null ? null : int.tryParse(after);
    if (after != null && before == null) throw Refused.wrong('No such page');
    final rows = db.select(
      '''
      $_selectComment WHERE c.report_id = ?2 AND (?3 IS NULL OR c.id < ?3)
        AND ${_notBlocked('c.user_id')}
      ORDER BY c.id DESC LIMIT ${pageLength + 1}
      ''',
      [user.id, reportId, before],
    );
    return Page([
      for (final row in rows.take(pageLength)) _comment(row),
    ], rows.length > pageLength ? '${rows[pageLength - 1]['id']}' : null);
  }

  Comment addComment(Account user, String reportId, String text) {
    if (checkComment(text) case final message?) throw Refused.invalid(message, field: 'text');
    final report = one(user, reportId);
    final now = _now().millisecondsSinceEpoch;
    // The answer to the first try may have been lost, and the user has pressed "Send" again.
    final last = comments(user, reportId).items.firstOrNull;
    if (last != null &&
        last.mine &&
        last.text == text.trim() &&
        now - last.createdAt.millisecondsSinceEpoch < _sameComment.inMilliseconds) {
      return last;
    }
    final id = db.transaction(() {
      db.execute(
        'INSERT INTO comments (report_id, user_id, text, created_at) VALUES (?, ?, ?, ?)',
        [reportId, user.id, text.trim(), now],
      );
      final id = db.lastInsertRowId;
      if (!report.mine) {
        _tell(report.author.id, NoticeKind.comment, reportId: reportId, commentId: id);
      }
      return id;
    });
    return comment(user, reportId, id);
  }

  void removeComment(Account user, int id, {String? reason}) {
    final row = _commentRow(user, id);
    if (row == null) throw Refused(404, (t) => t.commentGone);
    final comment = _comment(row);
    final why = _whyRemove(user, mine: comment.mine, reason: reason);
    db.transaction(() {
      db.execute('DELETE FROM comments WHERE id = ?', [id]);
      if (!comment.mine) {
        _tell(
          comment.author.id,
          NoticeKind.commentRemoved,
          reportId: row['report_id'] as String,
          text: comment.text,
          note: why,
        );
      }
    });
  }

  /// This comment on this report.
  Comment comment(Account user, String reportId, int id) {
    final row = _commentRow(user, id);
    if (row?['report_id'] != reportId) throw Refused(404, (t) => t.commentGone);
    return _comment(row!);
  }

  Row? _commentRow(Account user, int id) =>
      db.first('$_selectComment WHERE c.id = ?2', [user.id, id]);

  // -------------------------------------------------------------- notices

  void _tell(
    String userId,
    NoticeKind kind, {
    String? reportId,
    ReportStatus? status,
    int? commentId,
    String? text,
    String? note,
  }) => db.execute(
    '''
    INSERT INTO notices (user_id, kind, report_id, status, comment_id, text, note, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ''',
    [
      ...[userId, kind.name, reportId, status?.code, commentId, text, note],
      _now().millisecondsSinceEpoch,
    ],
  );

  ({List<Notice> notices, int unread}) notices(Account user) {
    // A notice of a comment goes with it, but the user may have blocked who wrote it.
    final mine =
        '''
      notices n LEFT JOIN comments c ON c.id = n.comment_id
      LEFT JOIN reports r ON r.id = n.report_id LEFT JOIN users u ON u.id = c.user_id
      WHERE n.user_id = ?1 AND ${_notBlocked('c.user_id')}
    ''';
    final rows = db.select(
      '''
      SELECT n.*, r.description, u.name AS comment_by, r.status = 'rejected' AS is_rejected,
        r.user_id = ?1 AS mine
      FROM $mine ORDER BY n.id DESC LIMIT $maxNotices
      ''',
      [user.id],
    );
    final unread = db.first('SELECT count(*) AS n FROM $mine AND n.read = 0', [user.id])!;
    return (
      notices: [
        for (final row in rows)
          Notice(
            id: row['id'] as int,
            kind: NoticeKind.values.byName(row['kind'] as String),
            // Not if the user can't open it: their comment may have been on one that was rejected.
            reportId: row['is_rejected'] == 1 && row['mine'] != 1 && !user.role.isStaff
                ? null
                : row['report_id'] as String?,
            text: (row['text'] ?? row['description'])! as String,
            status: ReportStatus.tryParse(row['status'] as String?),
            note: row['note'] as String?,
            commentBy: row['comment_by'] as String?,
            createdAt: _time(row['created_at']),
            read: row['read'] == 1,
          ),
      ],
      unread: unread['n'] as int,
    );
  }

  void readNotices(Account user, int upTo) => db.execute(
    'UPDATE notices SET read = 1 WHERE user_id = ? AND id <= ? AND read = 0',
    [user.id, upTo],
  );

  // -------------------------------------------------------------- numbers

  /// [offset] is how far the clock of the user is ahead of UTC. It says when a day starts.
  Stats stats({required int days, required Duration offset}) {
    const day = Duration.millisecondsPerDay;
    final now = _now().millisecondsSinceEpoch;
    final today = (now + offset.inMilliseconds) ~/ day;
    final first = today - days + 1;
    final counts = {
      for (final row in db.select(
        '''
        SELECT (created_at + ?1) / $day AS day, count(*) AS n FROM reports
        WHERE created_at >= ?2 GROUP BY 1
        ''',
        [offset.inMilliseconds, first * day - offset.inMilliseconds],
      ))
        row['day'] as int: row['n'] as int,
    };
    final byStatus = {
      for (final row in db.select('SELECT status, count(*) AS n FROM reports GROUP BY 1'))
        row['status'] as String: row['n'] as int,
    };
    int since(String column) =>
        db.first('SELECT count(*) AS n FROM reports WHERE $column > ?', [now - day])!['n'] as int;
    return Stats(
      byStatus: {for (final status in ReportStatus.known) status: byStatus[status.code] ?? 0},
      reportedLastDay: since('created_at'),
      resolvedLastDay: since('resolved_at'),
      days: [
        for (var d = first; d <= today; d++)
          DayCount(DateTime.fromMillisecondsSinceEpoch(d * day, isUtc: true), counts[d] ?? 0),
      ],
    );
  }

  static DateTime _time(Object? value) => DateTime.fromMillisecondsSinceEpoch(value! as int);

  static Report _report(Row row, [List<StatusChange>? changes]) => Report(
    id: row['id'] as String,
    description: row['description'] as String,
    latitude: row['latitude'] as double,
    longitude: row['longitude'] as double,
    address: row['address'] as String?,
    status: ReportStatus.parse(row['status']),
    photo: photoPath(row['photo']),
    createdAt: _time(row['created_at']),
    resolvedAt: row['resolved_at'] == null ? null : _time(row['resolved_at']),
    author: _author(row, row['author']),
    votes: row['votes'] as int,
    voted: row['voted'] == 1,
    comments: row['shown_comments'] as int,
    mine: row['mine'] == 1,
    changes: changes,
  );

  static Comment _comment(Row row) => Comment(
    id: row['id'] as int,
    text: row['text'] as String,
    createdAt: _time(row['created_at']),
    author: _author(row, row['name']),
    mine: row['mine'] == 1,
  );

  static Person _author(Row row, Object? name) => Person(
    id: row['user_id'] as String,
    name: name! as String,
    avatar: photoPath(row['avatar']),
    isStaff: Role.parse(row['role']).isStaff,
  );
}
