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
      for (final kind in NoticeKind.values)
        (
          Notice(
            id: 8,
            kind: kind,
            reportId: kind == NoticeKind.status ? 'r' : null,
            text: 'Pothole',
            status: kind == NoticeKind.status ? ReportStatus.rejected : null,
            note: kind == NoticeKind.status ? 'Not ours' : null,
            commentBy: kind == NoticeKind.comment ? 'Ann' : null,
            createdAt: time,
            read: false,
          ).toJson(),
          (Json json) => Notice.fromJson(json).toJson(),
        ),
      (
        Flagged(
          report: report(),
          comment: Comment(id: 7, text: 'Hi', createdAt: time, author: person, mine: false),
          reasons: const {FlagReason.spam: 2, FlagReason.other: 1},
          notes: const ['Look'],
          at: time,
        ).toJson(),
        (Json json) => Flagged.fromJson(json).toJson(),
      ),
      (
        PersonDetails(account: account, reports: 1, comments: 2, suspended: 'Spam').toJson(),
        (Json json) => PersonDetails.fromJson(json).toJson(),
      ),
      for (final area in [null, const Area(south: 2.9, west: 101.4, north: 3.4, east: 102)])
        (
          About(contact: 'city@example.org', area: area).toJson(),
          (Json json) => About.fromJson(json).toJson(),
        ),
      (
        Stats(
          byStatus: {for (final status in ReportStatus.values) status: status.index + 1},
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

  test('what a newer server knows does not keep the app from the rest', () {
    for (final code in ['assigned', 'other']) {
      expect(ReportStatus.tryParse(code), isNull);
      expect(ReportStatus.parse(code), ReportStatus.other);
    }
    for (final status in ReportStatus.known) {
      expect(ReportStatus.parse(status.code), status);
    }
    expect(Role.parse('king'), Role.user);
    expect(FlagReason.parse('boring'), FlagReason.other);
    final notice = Notice.fromJson({
      'id': 1,
      'kind': 'party',
      'text': 'Come',
      'createdAt': '2026-05-20T12:00:00.000Z',
      'read': false,
    });
    expect((notice.kind, notice.reportId), (NoticeKind.other, null));
    final stats = Stats.fromJson({
      'byStatus': {'pending': 1, 'assigned': 2, 'planned': 3},
      'reportedLastDay': 0,
      'resolvedLastDay': 0,
      'days': <Object?>[],
    });
    expect((stats.byStatus[ReportStatus.other], stats.total), (5, 6));
  });

  test('an area can go over the date line', () {
    const city = Area(south: 2.9, west: 101.4, north: 3.4, east: 102);
    expect(city.contains(3.1, 101.7), isTrue);
    for (final (latitude, longitude) in [(3.5, 101.7), (2.8, 101.7), (3.1, 101.3), (3.1, 102.1)]) {
      expect(city.contains(latitude, longitude), isFalse);
    }
    const fiji = Area(south: -20, west: 176, north: -15, east: -178);
    expect(fiji.contains(-17, 178), isTrue);
    expect(fiji.contains(-17, -179), isTrue);
    expect(fiji.contains(-17, 0), isFalse);
  });

  test('staff are moderators and admins', () {
    expect(Role.values.where((role) => role.isStaff), [Role.moderator, Role.admin]);
  });

  test('the total of the numbers counts every status', () {
    final stats = Stats(
      byStatus: {for (final status in ReportStatus.known) status: 2},
      reportedLastDay: 0,
      resolvedLastDay: 0,
      days: const [],
    );
    expect(stats.total, 8);
  });
}
