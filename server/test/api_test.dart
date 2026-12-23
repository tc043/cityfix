import 'package:cityfix_server/testing.dart';
import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:test/test.dart';

/// The smallest thing that looks like a JPEG.
const jpeg = [0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3];

NewReport pothole(String id, {List<int>? photo}) => NewReport(
  id: 'report-number-$id'.padRight(16, '0'),
  description: 'Pothole $id',
  latitude: 3.139,
  longitude: 101.6869,
  address: 'Jalan Ampang',
  createdAt: DateTime.now(),
  photo: photo,
);

void main() {
  late TestServer server;
  setUp(() => server = TestServer());
  tearDown(() => server.close());

  test('a report from start to end', () async {
    final ann = await server.join('Ann');
    final bob = await server.join('Bob');
    final mod = await server.join('Mod', role: Role.moderator);

    final report = await ann.send(pothole('1', photo: jpeg));
    expect(report.photo, startsWith('/photos/'));
    expect((await ann.send(pothole('1'))).photo, report.photo, reason: 'sent twice');

    expect((await bob.vote(report.id, on: true)).votes, 1);
    expect((await bob.vote(report.id, on: true)).votes, 1);
    await bob.addComment(report.id, 'I fell into it');
    await mod.setStatus(report.id, ReportStatus.resolved);

    final (:notices, :unread) = await ann.notices();
    expect(unread, 2);
    expect(notices.first.status, ReportStatus.resolved);
    expect(notices.last.commentBy, 'Bob');
    await ann.readNotices(notices.first.id);
    expect((await ann.notices()).unread, 0);

    final stats = await ann.stats();
    expect(stats.byStatus[ReportStatus.resolved], 1);
    expect(stats.resolvedLastDay, 1);
    expect(stats.days, hasLength(7));
    expect(stats.days.last.count, 1);
    final pins = await ann.pins(south: 3, west: 101, north: 4, east: 102);
    expect(pins.single.id, report.id);

    await ann.removeReport(report.id);
    expect(server.db.select('SELECT * FROM photos'), isEmpty);
    expect(server.db.select('SELECT * FROM comments'), isEmpty);
  });

  test('nobody can make themselves an admin, or change what is not theirs', () async {
    final ann = await server.join('Ann');
    final bob = await server.join('Bob');
    final report = await ann.send(pothole('1'));
    final refused = throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403));
    await expectLater(ann.setStatus(report.id, ReportStatus.resolved), refused);
    await expectLater(bob.removeReport(report.id), refused);
    expect((await ann.me()).role, Role.user);
  });

  test('pages leave nothing out and give nothing twice', () async {
    final ann = await server.join('Ann');
    for (var i = 0; i < 45; i++) {
      await ann.send(pothole('$i-of-many-reports'));
    }
    for (final sort in ReportSort.values) {
      final seen = <String>[];
      String? after;
      do {
        final page = await ann.reports(sort: sort, after: after);
        seen.addAll(page.items.map((r) => r.id));
        after = page.next;
      } while (after != null);
      expect(seen, hasLength(45));
      expect(seen.toSet(), hasLength(45));
    }
  });
}
