import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:sqlite3/sqlite3.dart';

import 'database.dart';
import 'errors.dart';
import 'photos.dart';

/// The reports, and what people do with them.
class Reports {
  Reports(this.db, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final Database db;
  final DateTime Function() _now;

  static const pageLength = 20;
  static const maxPins = 1000;
  static const maxNotices = 50;

  /// A report that waited on a phone for longer than this counts from when it arrives.
  static const longestWait = Duration(days: 30);

  /// The same words from the same user within this time are the same comment, sent once more.
  static const _sameComment = Duration(minutes: 10);

  static final _id = RegExp(r'^[A-Za-z0-9_-]{16,64}$');

  static const _select = '''
    SELECT r.*, u.name AS author, u.avatar,
      EXISTS (SELECT 1 FROM votes v WHERE v.report_id = r.id AND v.user_id = ?1) AS voted,
      r.user_id = ?1 AS mine
    FROM reports r JOIN users u ON u.id = r.user_id
  ''';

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
      if (own) 'r.user_id = ?1',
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

  List<ReportPin> pins(double south, double west, double north, double east) {
    // East of the date line, a map goes from 170 to -170.
    final between = west <= east
        ? 'longitude BETWEEN ?3 AND ?4'
        : '(longitude >= ?3 OR longitude <= ?4)';
    return [
      for (final row in db.select(
        '''
        SELECT id, latitude, longitude, status FROM reports
        WHERE latitude BETWEEN ?1 AND ?2 AND $between AND status != 'rejected'
        ORDER BY created_at DESC LIMIT $maxPins
        ''',
        [south, north, west, east],
      ))
        ReportPin(
          id: row['id'] as String,
          latitude: row['latitude'] as double,
          longitude: row['longitude'] as double,
          status: ReportStatus.parse(row['status']),
        ),
    ];
  }

  /// Everything that is about one report goes through here. A rejected one is only there for staff
  /// and for who reported it.
  Report one(Account user, String id) {
    final row = db.first('$_select WHERE r.id = ?2', [user.id, id]);
    final report = row == null ? null : _report(row);
    if (report == null ||
        (report.status == ReportStatus.rejected && !report.mine && !user.role.isStaff)) {
      throw Refused(404, (t) => t.reportGone);
    }
    return report;
  }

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

  void remove(Account user, String id) {
    if (!one(user, id).mine && !user.role.isStaff) throw Refused.notAllowed();
    db.execute('DELETE FROM reports WHERE id = ?', [id]);
  }

  Report setStatus(Account user, String id, ReportStatus status) {
    if (!user.role.isStaff) throw Refused.notAllowed();
    final report = one(user, id);
    if (report.status == status) return report;
    final now = _now().millisecondsSinceEpoch;
    db.transaction(() {
      db.execute('UPDATE reports SET status = ?, resolved_at = ? WHERE id = ?', [
        status.code,
        status == ReportStatus.resolved ? now : null,
        id,
      ]);
      if (!report.mine) {
        db.execute(
          'INSERT INTO notices (user_id, report_id, status, created_at) VALUES (?, ?, ?, ?)',
          [report.author.id, id, status.code, now],
        );
      }
    });
    return one(user, id);
  }

  Report vote(Account user, String id, {required bool on}) {
    one(user, id);
    db.execute(
      on
          ? 'INSERT OR IGNORE INTO votes (report_id, user_id) VALUES (?, ?)'
          : 'DELETE FROM votes WHERE report_id = ? AND user_id = ?',
      [id, user.id],
    );
    return one(user, id);
  }

  // -------------------------------------------------------------- comments

  Page<Comment> comments(Account user, String reportId, {String? after}) {
    one(user, reportId);
    final before = after == null ? null : int.tryParse(after);
    if (after != null && before == null) throw Refused.wrong('No such page');
    final rows = db.select(
      '''
      SELECT c.*, u.name, u.avatar FROM comments c JOIN users u ON u.id = c.user_id
      WHERE c.report_id = ?1 AND (?2 IS NULL OR c.id < ?2) ORDER BY c.id DESC LIMIT ?3
      ''',
      [reportId, before, pageLength + 1],
    );
    return Page([
      for (final row in rows.take(pageLength)) _comment(user, row),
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
        db.execute(
          'INSERT INTO notices (user_id, report_id, comment_id, created_at) VALUES (?, ?, ?, ?)',
          [report.author.id, reportId, id, now],
        );
      }
      return id;
    });
    return _comment(user, _commentRow(id)!);
  }

  void removeComment(Account user, int id) {
    final row = _commentRow(id);
    if (row == null) throw Refused(404, (t) => t.commentGone);
    if (row['user_id'] != user.id && !user.role.isStaff) throw Refused.notAllowed();
    db.execute('DELETE FROM comments WHERE id = ?', [id]);
  }

  Row? _commentRow(int id) => db.first(
    'SELECT c.*, u.name, u.avatar FROM comments c JOIN users u ON u.id = c.user_id WHERE c.id = ?',
    [id],
  );

  // -------------------------------------------------------------- notices

  ({List<Notice> notices, int unread, int flagged}) notices(Account user) {
    final rows = db.select(
      '''
      SELECT n.*, r.description, u.name AS comment_by FROM notices n
      JOIN reports r ON r.id = n.report_id
      LEFT JOIN comments c ON c.id = n.comment_id
      LEFT JOIN users u ON u.id = c.user_id
      WHERE n.user_id = ? ORDER BY n.id DESC LIMIT $maxNotices
      ''',
      [user.id],
    );
    final unread = db.first('SELECT count(*) AS n FROM notices WHERE user_id = ? AND read = 0', [
      user.id,
    ])!;
    return (
      notices: [
        for (final row in rows)
          Notice(
            id: row['id'] as int,
            kind: row['status'] == null ? NoticeKind.comment : NoticeKind.status,
            reportId: row['report_id'] as String,
            text: row['description'] as String,
            status: ReportStatus.tryParse(row['status'] as String?),
            commentBy: row['comment_by'] as String?,
            createdAt: _time(row['created_at']),
            read: row['read'] == 1,
          ),
      ],
      unread: unread['n'] as int,
      flagged: 0,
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

  static Report _report(Row row) => Report(
    id: row['id'] as String,
    description: row['description'] as String,
    latitude: row['latitude'] as double,
    longitude: row['longitude'] as double,
    address: row['address'] as String?,
    status: ReportStatus.parse(row['status']),
    photo: photoPath(row['photo']),
    createdAt: _time(row['created_at']),
    resolvedAt: row['resolved_at'] == null ? null : _time(row['resolved_at']),
    author: Person(
      id: row['user_id'] as String,
      name: row['author'] as String,
      avatar: photoPath(row['avatar']),
    ),
    votes: row['votes'] as int,
    voted: row['voted'] == 1,
    comments: row['comments'] as int,
    mine: row['mine'] == 1,
  );

  static Comment _comment(Account user, Row row) => Comment(
    id: row['id'] as int,
    text: row['text'] as String,
    createdAt: _time(row['created_at']),
    author: Person(
      id: row['user_id'] as String,
      name: row['name'] as String,
      avatar: photoPath(row['avatar']),
    ),
    mine: row['user_id'] == user.id,
  );
}
