import 'dart:convert';

import 'package:cityfix_server/cityfix_server.dart';
import 'package:cityfix_server/src/reports.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late Clock clock;
  late TestServer server;
  late CityFixClient ann, mod;
  setUp(() async {
    clock = Clock();
    server = TestServer(now: clock.call);
    ann = await server.join('Ann');
    mod = await server.join('Mod', role: Role.moderator);
  });
  tearDown(() => server.close());

  group('stats', () {
    Future<Stats> stats({int days = 3, int offset = 0}) async => Stats.fromJson(
      jsonDecode(
            (await server.ask(
              'GET',
              '/api/stats?days=$days&offset=$offset',
              token: ann.token,
            )).body,
          )
          as Json,
    );

    /// How many there are for each day of the month.
    Future<Map<int, int>> counts(int offset) async => {
      for (final day in (await stats(offset: offset)).days) day.day.day: day.count,
    };

    test('count by status, and what the last 24 hours brought', () async {
      final now = clock.time;
      Future<void> send(String name, Duration ago) =>
          ann.send(pothole(name, at: now.subtract(ago)));
      await send('1', const Duration(hours: 23, minutes: 59));
      await send('2', const Duration(hours: 24));
      await send('3', Duration.zero);
      await send('4', const Duration(days: 10));
      await mod.setStatus(reportId('1'), ReportStatus.resolved);
      await mod.setStatus(reportId('4'), ReportStatus.resolved);
      await mod.setStatus(reportId('2'), ReportStatus.rejected, note: 'No');
      final seen = await stats();
      expect(seen.byStatus, {
        ReportStatus.pending: 1,
        ReportStatus.inProgress: 0,
        ReportStatus.resolved: 2,
        ReportStatus.rejected: 1,
      });
      expect(seen.total, 4);
      expect((seen.reportedLastDay, seen.resolvedLastDay), (2, 2));
      clock.pass(const Duration(days: 1));
      final later = await stats();
      expect((later.reportedLastDay, later.resolvedLastDay), (0, 0));
      await mod.setStatus(reportId('1'), ReportStatus.pending);
      expect((await stats()).byStatus[ReportStatus.resolved], 1);
    });

    test('a day starts when it does for the user', () async {
      Future<void> at(String name, DateTime time) => ann.send(pothole(name, at: time));
      await at('1', DateTime.utc(2026, 5, 19, 23, 59, 59, 999));
      await at('2', DateTime.utc(2026, 5, 20));
      await at('3', DateTime.utc(2026, 5, 19, 15, 59)); // One minute to midnight in Malaysia.
      await at('4', DateTime.utc(2026, 5, 19, 16));
      await at('5', DateTime.utc(2026, 5, 20, 6, 59)); // One minute to midnight in Phoenix.
      await at('6', DateTime.utc(2026, 5, 20, 7));
      await at('7', DateTime.utc(2026, 5, 17, 15, 59)); // Around the start of all three days.
      await at('8', DateTime.utc(2026, 5, 17, 16));
      expect(await counts(0), {18: 0, 19: 3, 20: 3});
      expect(await counts(8 * 60), {18: 1, 19: 1, 20: 5});
      expect(await counts(-7 * 60), {18: 0, 19: 5, 20: 1});
      // Already the 21st, and still the 19th.
      expect(await counts(14 * 60), {19: 0, 20: 6, 21: 0});
      expect(await counts(-13 * 60), {17: 2, 18: 0, 19: 6});
      expect(await counts(5 * 60 + 45), {18: 0, 19: 2, 20: 4});
    });

    test('leave no day out, also over the end of a month and a leap day', () async {
      clock.time = DateTime.utc(2028, 3, 1, 12);
      ann = await server.join('Bob');
      final days = (await stats(days: 366)).days;
      expect(days, hasLength(366));
      expect(days.first.day, DateTime(2027, 3, 2));
      expect(days.map((day) => day.day), contains(DateTime(2028, 2, 29)));
      expect(days.last.day, DateTime(2028, 3, 1));
    });

    test('refuse numbers that make no sense', () async {
      for (final query in [
        '',
        'days=7',
        'offset=0',
        'days=0&offset=0',
        'days=367&offset=0',
        'days=-1&offset=0',
        'days=1e2&offset=0',
        'days=99999999999999999999&offset=0',
        'days=7&offset=841',
        'days=7&offset=-841',
        'days=7&offset=NaN',
      ]) {
        final answer = await server.ask('GET', '/api/stats?$query', token: ann.token);
        expect(answer.statusCode, 400, reason: query);
      }
    });
  });

  group('pins', () {
    Future<List<String>> pins(double south, double west, double north, double east) async => [
      for (final pin in await ann.pins(south: south, west: west, north: north, east: east))
        pin.id.replaceAll('_', ''),
    ];

    Future<void> at(String name, double latitude, double longitude) => ann.send(
      NewReport(
        id: reportId(name),
        description: name,
        latitude: latitude,
        longitude: longitude,
        createdAt: clock.time,
      ),
    );

    test('are those in the area, also over the date line', () async {
      await at('city', 3.1, 101.6);
      await at('north', 4.1, 101.6);
      await at('fiji', -17, 179.5);
      await at('samoa', -14, -172);
      await at('pole', 90, 180);
      expect(await pins(3, 101, 4, 102), ['city']);
      expect(await pins(3.1, 101.6, 3.1, 101.6), ['city']);
      expect(await pins(-20, 170, 0, -170), unorderedEquals(['fiji', 'samoa']));
      expect(await pins(-90, -180, 90, 180), hasLength(5));
      expect(await pins(4, 101, 3, 102), isEmpty);
    });

    test('are the newest 1000', () async {
      final id = (await ann.me()).id;
      for (var i = 0; i < Reports.maxPins + 5; i++) {
        server.db.execute(
          'INSERT INTO reports (id, user_id, description, latitude, longitude, created_at) '
          'VALUES (?, ?, ?, ?, ?, ?)',
          ['$i', id, 'Pothole', 3 + i / 10000, 101, i],
        );
      }
      final all = await pins(-90, -180, 90, 180);
      expect(all, hasLength(Reports.maxPins));
      expect(all.first, '${Reports.maxPins + 4}');
      expect(all.last, '5');
    });

    test('are only those with the statuses that were asked for', () async {
      const all = [...ReportStatus.known];
      for (final status in all) {
        await at(status.name, 3.1, 101.6);
        if (status == ReportStatus.pending) continue;
        await mod.setStatus(reportId(status.name), status, note: 'So');
      }
      for (final (status, seen) in [
        (null, ['pending', 'inProgress', 'resolved']),
        (ReportStatus.open, ['pending', 'inProgress']),
        ({ReportStatus.resolved}, ['resolved']),
        // Nobody gets these, not even staff.
        ({ReportStatus.rejected}, <String>[]),
        ({ReportStatus.resolved, ReportStatus.rejected}, ['resolved']),
      ]) {
        for (final user in [ann, mod]) {
          final pins = await user.pins(south: 3, west: 101, north: 4, east: 102, status: status);
          expect(pins.map((pin) => pin.id.replaceAll('_', '')), unorderedEquals(seen));
          expect(pins.map((pin) => pin.status.name), unorderedEquals(seen));
        }
      }
      for (final wrong in ['', 'gone', 'pending,', 'pending,gone', 'pending%20']) {
        final path = '/api/pins?south=3&west=101&north=4&east=102&status=$wrong';
        expect((await server.ask('GET', path, token: ann.token)).statusCode, 400, reason: wrong);
      }
    });

    test('are all there, also if the newest are elsewhere', () async {
      final id = (await ann.me()).id;
      server.db.transaction(() {
        for (var i = 0; i < Reports.maxPins * 4; i++) {
          // The oldest are in the city, but for one.
          final latitude = i < 700 || i == Reports.maxPins * 4 - 1 ? 3.1 : 50;
          server.db.execute(
            'INSERT INTO reports (id, user_id, description, latitude, longitude, created_at) '
            'VALUES (?, ?, ?, ?, ?, ?)',
            ['$i', id, 'Pothole', latitude, 101.6, i],
          );
        }
      });
      final city = await pins(3, 101, 4, 102);
      expect(city, hasLength(701));
      expect(city.take(3), ['${Reports.maxPins * 4 - 1}', '699', '698']);
      expect(city.last, '0');
    });

    test('refuse sides that are no numbers', () async {
      for (final south in ['', 'NaN', '1e999', '-Infinity', 'x', '3,1']) {
        final answer = await server.ask(
          'GET',
          '/api/pins?south=$south&west=101&north=4&east=102',
          token: ann.token,
        );
        expect(answer.statusCode, 400, reason: south);
        expect(answer.body, contains('south has to be a number'));
      }
    });
  });
}
