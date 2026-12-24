import 'dart:convert';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:test/test.dart';

void main() {
  /// What arrives on the other side.
  Json sent(Json json) => jsonDecode(jsonEncode(json)) as Json;

  final time = DateTime(2026, 5, 20, 12, 30, 15, 123);
  const person = Person(id: 'p', name: 'Ann', avatar: '/photos/1');
  final account = Account(
    id: 'a',
    name: 'Bob',
    email: 'bob@example.org',
    role: Role.moderator,
    createdAt: time,
  );
  Report report({bool full = true}) => Report(
    id: 'r',
    description: 'Pothole "deep" 🕳️',
    latitude: 3,
    longitude: 101.6869,
    address: full ? 'Jalan Ampang' : null,
    status: full ? ReportStatus.resolved : ReportStatus.inProgress,
    photo: full ? '/photos/2' : null,
    createdAt: time,
    resolvedAt: full ? time.add(const Duration(days: 1)) : null,
    author: person,
    votes: 2,
    voted: full,
    comments: 3,
    mine: !full,
  );

  test('everything comes out as it went in', () {
    for (final (json, back) in [
      (person.toJson(), (Json json) => Person.fromJson(json).toJson()),
      (account.toJson(), (Json json) => Account.fromJson(json).toJson()),
      (report().toJson(), (Json json) => Report.fromJson(json).toJson()),
      (report(full: false).toJson(), (Json json) => Report.fromJson(json).toJson()),
      (
        const ReportPin(
          id: 'r',
          latitude: -3.5,
          longitude: 101,
          status: ReportStatus.pending,
        ).toJson(),
        (Json json) => ReportPin.fromJson(json).toJson(),
      ),
      (
        Comment(id: 7, text: 'Hi', createdAt: time, author: person, mine: true).toJson(),
        (Json json) => Comment.fromJson(json).toJson(),
      ),
      for (final status in [ReportStatus.rejected, null])
        (
          Notice(
            id: 8,
            reportId: 'r',
            description: 'Pothole',
            status: status,
            commentBy: status == null ? 'Ann' : null,
            createdAt: time,
            read: false,
          ).toJson(),
          (Json json) => Notice.fromJson(json).toJson(),
        ),
      (
        Stats(
          byStatus: {for (final status in ReportStatus.values) status: status.index},
          reportedLastDay: 1,
          resolvedLastDay: 2,
          days: [DayCount(DateTime(2026, 5, 19), 0), DayCount(DateTime(2026, 5, 20), 4)],
        ).toJson(),
        (Json json) => Stats.fromJson(json).toJson(),
      ),
    ]) {
      expect(back(sent(json)), json);
    }
  });

  test('times go as UTC and are shown as the time of the user', () {
    final json = sent(report().toJson());
    expect(json['createdAt'], endsWith('Z'));
    final back = Report.fromJson(json);
    expect(back.createdAt, time);
    expect(back.createdAt.isUtc, isFalse);
    // A day is the same for everyone.
    expect(DayCount.fromJson(const {'day': '2026-05-20', 'count': 1}).day, DateTime(2026, 5, 20));
  });

  test('whole numbers are places too', () {
    final json = {...report().toJson(), 'latitude': 3, 'longitude': -101};
    final back = Report.fromJson(sent(json));
    expect((back.latitude, back.longitude), (3.0, -101.0));
  });

  test('what is not known is an error, not a guess', () {
    expect(ReportStatus.tryParse('gone'), isNull);
    expect(() => ReportStatus.parse('gone'), throwsFormatException);
    expect(() => ReportStatus.parse(null), throwsFormatException);
    expect(() => Role.parse('king'), throwsArgumentError);
    for (final status in ReportStatus.values) {
      expect(ReportStatus.parse(status.code), status);
    }
  });

  test('staff are moderators and admins', () {
    expect(Role.values.where((role) => role.isStaff), [Role.moderator, Role.admin]);
  });

  test('the total of the numbers counts every status', () {
    final stats = Stats(
      byStatus: {for (final status in ReportStatus.values) status: 2},
      reportedLastDay: 0,
      resolvedLastDay: 0,
      days: const [],
    );
    expect(stats.total, 8);
  });
}
