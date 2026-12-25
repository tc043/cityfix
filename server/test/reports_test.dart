import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart' as shelf;
import 'package:test/test.dart';

import 'support.dart';

void main() {
  final clock = Clock();
  late TestServer server;
  late CityFixClient ann, bob, mod;
  setUp(() async {
    server = TestServer(now: clock.call);
    ann = await server.join('Ann');
    bob = await server.join('Bob');
    mod = await server.join('Mod', role: Role.moderator);
  });
  tearDown(() => server.close());

  NewReport report(String name, {List<int>? photo, DateTime? at}) =>
      pothole(name, photo: photo, at: at ?? clock.time);

  Future<List<String>> all(
    CityFixClient user, {
    ReportStatus? status,
    ReportSort sort = ReportSort.newest,
    bool mine = false,
    Future<void> Function()? between,
  }) async {
    final ids = <String>[];
    String? after;
    do {
      final page = await user.reports(status: status, sort: sort, mine: mine, after: after);
      expect(page.items, hasLength(lessThanOrEqualTo(20)));
      ids.addAll(page.items.map((r) => r.id));
      after = page.next;
      await between?.call();
    } while (after != null);
    return ids;
  }

  group('a new report', () {
    test('is there as it was sent', () async {
      final sent = await ann.send(report('1', photo: jpeg));
      final got = await bob.report(sent.id);
      expect(got.description, 'Pothole 1');
      expect((got.latitude, got.longitude, got.address), (3.139, 101.6869, 'Jalan Ampang'));
      expect(got.status, ReportStatus.pending);
      expect(got.createdAt.isAtSameMomentAs(clock.time), isTrue);
      expect((got.votes, got.voted, got.comments, got.resolvedAt), (0, false, 0, null));
      expect((sent.mine, got.mine, got.author.name), (true, false, 'Ann'));
      final photo = await server.ask('GET', got.photo!);
      expect(photo.bodyBytes, jpeg);
    });

    test('sent twice at the same moment is there once', () async {
      final both = await Future.wait([
        for (var i = 0; i < 5; i++) ann.send(report('1', photo: jpeg)),
      ]);
      expect(both.map((r) => r.photo).toSet(), hasLength(1));
      expect(server.count('reports'), 1);
      expect(server.count('photos'), 1);
    });

    test('sent again stays as it is by now', () async {
      await ann.send(report('1'));
      await mod.setStatus(reportId('1'), ReportStatus.rejected, note: 'No');
      expect((await ann.send(report('1', photo: jpeg))).status, ReportStatus.rejected);
      expect(server.count('photos'), 0);
    });

    test('can not take the ID of another', () async {
      await ann.send(report('1'));
      await expectLater(bob.send(report('1', photo: jpeg)), refused(409));
      expect((await ann.report(reportId('1'))).author.name, 'Ann');
      expect(server.count('photos'), 0);
    });

    test('that waited on the phone keeps its time, unless that makes no sense', () async {
      Future<DateTime> kept(String name, Duration ago) async =>
          (await ann.send(report(name, at: clock.time.subtract(ago)))).createdAt.toUtc();
      expect(await kept('1', const Duration(days: 29)), DateTime.utc(2026, 4, 21, 12));
      expect(await kept('2', const Duration(days: 31)), clock.time);
      expect(await kept('3', const Duration(hours: -1)), clock.time);
    });

    test('has the right time from a phone with a wrong clock', () async {
      final phone = CityFixClient(
        TestServer.address,
        client: server.httpClient,
        now: () => clock.time.subtract(const Duration(days: 5)),
      )..token = ann.token;
      Future<DateTime> sent(String name, Duration ago) async => (await phone.send(
        report(name, at: clock.time.subtract(const Duration(days: 5) + ago)),
      )).createdAt.toUtc();
      expect(await sent('1', Duration.zero), clock.time);
      expect(
        await sent('2', const Duration(hours: 2)),
        clock.time.subtract(const Duration(hours: 2)),
      );
    });

    test('has an address that is not too long, and no half characters', () async {
      final sent = await ann.send(
        NewReport(
          id: reportId('1'),
          description: 'Pothole',
          latitude: 0,
          longitude: 0,
          address: ' ${'a' * 299}🕳️🕳️',
          createdAt: clock.time,
        ),
      );
      expect(sent.address, '${'a' * 299}🕳');
    });

    test('leaves no photo behind when it goes wrong', () async {
      server.db.execute('''
        CREATE TRIGGER broken BEFORE INSERT ON reports BEGIN SELECT RAISE(ABORT, 'no'); END;
      ''');
      await logOf(() => expectLater(ann.send(report('1', photo: jpeg)), refused(500)));
      expect(server.count('photos'), 0);
      server.db.execute('DROP TRIGGER broken');
      await ann.send(report('1', photo: jpeg));
    });
  });

  group('who may do what', () {
    setUp(() => ann.send(report('1', photo: jpeg)));

    test('only staff change the status', () async {
      for (final user in [ann, bob]) {
        await expectLater(user.setStatus(reportId('1'), ReportStatus.resolved), refused(403));
      }
      final resolved = await mod.setStatus(reportId('1'), ReportStatus.resolved);
      expect(resolved.resolvedAt!.isAtSameMomentAs(clock.time), isTrue);
      final again = await mod.setStatus(reportId('1'), ReportStatus.inProgress);
      expect(again.resolvedAt, isNull);
    });

    test('its author and staff remove it, with its photo', () async {
      await expectLater(bob.removeReport(reportId('1')), refused(403));
      await ann.removeReport(reportId('1'));
      expect(server.count('photos'), 0);
      await expectLater(ann.removeReport(reportId('1')), refused(404));
      await ann.send(report('2', photo: jpeg));
      await mod.removeReport(reportId('2'), reason: 'No');
      expect(server.count('reports'), 0);
      expect(server.count('photos'), 0);
    });

    test('it counts who they are when the request is complete, not when it starts', () async {
      Future<int> resolve(void Function() meanwhile) async {
        final request = http.StreamedRequest(
          'PUT',
          TestServer.address.resolve('/api/reports/${reportId('1')}/status'),
        )..headers['authorization'] = 'Bearer ${mod.token}';
        request.sink.add(utf8.encode('{"status": '));
        final answer = server.handler(
          shelf.Request(
            request.method,
            request.url,
            headers: request.headers,
            body: request.finalize(),
          ),
        );
        await pumpEventQueue();
        meanwhile();
        request.sink.add(utf8.encode('"resolved"}'));
        await request.sink.close();
        return (await answer).statusCode;
      }

      expect(await resolve(() => server.db.execute("UPDATE users SET role = 'user'")), 403);
      server.db.execute("UPDATE users SET role = 'moderator' WHERE name = 'Mod'");
      expect(await resolve(() => server.db.execute('DELETE FROM sessions')), 401);
      expect(server.db.select('SELECT status FROM reports').single['status'], 'pending');
    });

    test('without a token, nobody does anything', () async {
      const id = '/api/reports/1_______________';
      for (final (method, path) in const [
        ('GET', '/api/me'),
        ('PATCH', '/api/me'),
        ('PUT', '/api/me/avatar'),
        ('DELETE', '/api/me/avatar'),
        ('DELETE', '/api/me'),
        ('POST', '/api/me/password'),
        ('POST', '/api/logout'),
        ('GET', '/api/reports'),
        ('GET', '/api/pins?south=-90&west=-180&north=90&east=180'),
        ('GET', id),
        ('PUT', id),
        ('DELETE', id),
        ('PUT', '$id/status'),
        ('PUT', '$id/vote'),
        ('DELETE', '$id/vote'),
        ('GET', '$id/comments'),
        ('POST', '$id/comments'),
        ('DELETE', '/api/comments/1'),
        ('GET', '/api/notices'),
        ('POST', '/api/notices/read'),
        ('GET', '/api/stats?days=7&offset=0'),
        ('POST', '/api/flags'),
        ('GET', '/api/flags'),
        ('DELETE', '/api/flags'),
        ('GET', '/api/blocks'),
        ('PUT', '/api/blocks/1'),
        ('DELETE', '/api/blocks/1'),
        ('GET', '/api/people'),
        ('GET', '/api/people/1'),
        ('PUT', '/api/people/1/suspended'),
        ('DELETE', '/api/people/1/suspended'),
      ]) {
        for (final token in [null, '', 'made up']) {
          final answer = await server.ask(method, path, token: token);
          expect(answer.statusCode, 401, reason: '$method $path');
        }
      }
    });
  });

  group('a rejected report', () {
    final id = reportId('bad');
    late int comment;
    setUp(() async {
      await ann.send(report('bad'));
      await ann.send(report('good'));
      comment = (await bob.addComment(id, 'I see it')).id;
      await bob.vote(id, on: true);
      await mod.setStatus(id, ReportStatus.rejected, note: 'It is somewhere else');
    });

    test('is not there for others, whatever they ask', () async {
      expect(await all(bob), [reportId('good')]);
      expect(await all(bob, sort: ReportSort.votes), [reportId('good')]);
      expect(await all(bob, status: ReportStatus.rejected), isEmpty);
      expect(await all(bob, status: ReportStatus.rejected, sort: ReportSort.votes), isEmpty);
      expect(await all(bob, status: ReportStatus.rejected, mine: true), isEmpty);
      for (final ask in <Future<void> Function()>[
        () => bob.report(id),
        () => bob.vote(id, on: true),
        () => bob.vote(id, on: false),
        () => bob.comments(id),
        () => bob.addComment(id, 'Hello?'),
        () => bob.removeReport(id),
      ]) {
        await expectLater(ask(), refused(404));
      }
      expect((await ann.report(id)).votes, 1);
      expect((await bob.notices()).notices, isEmpty);
      // What they wrote themselves is still theirs to remove.
      await bob.removeComment(comment);
    });

    test('is there for who reported it, but not among those of all', () async {
      expect(await all(ann), [reportId('good')]);
      expect(await all(ann, mine: true), [reportId('good'), id]);
      expect(await all(ann, status: ReportStatus.rejected), [id]);
      expect((await ann.report(id)).status, ReportStatus.rejected);
      expect((await ann.comments(id)).items, hasLength(1));
    });

    test('is there for staff who ask for it', () async {
      expect(await all(mod), [reportId('good')]);
      expect(await all(mod, status: ReportStatus.rejected), [id]);
      expect(await all(mod, status: ReportStatus.rejected, mine: true), isEmpty);
      expect((await mod.setStatus(id, ReportStatus.pending)).status, ReportStatus.pending);
      expect(await all(bob), hasLength(2));
    });

    test("is on nobody's map", () async {
      for (final user in [ann, bob, mod]) {
        final pins = await user.pins(south: -90, west: -180, north: 90, east: 180);
        expect(pins.map((pin) => pin.id), [reportId('good')]);
      }
    });
  });

  group('votes', () {
    final id = reportId('1');
    setUp(() => ann.send(report('1')));

    test('are one for each user', () async {
      await Future.wait([for (var i = 0; i < 5; i++) bob.vote(id, on: true)]);
      final voted = await mod.vote(id, on: true);
      expect((voted.votes, voted.voted), (2, true));
      await bob.vote(id, on: false);
      final again = await bob.vote(id, on: false);
      expect((again.votes, again.voted), (1, false));
      await expectLater(bob.vote(reportId('2'), on: true), refused(404));
    });

    test('are not for their own report', () async {
      await expectLater(
        ann.vote(id, on: true),
        refused(403, message: "You can't vote for your own report"),
      );
      expect((await ann.vote(id, on: false)).votes, 0);
    });

    test('come from who registered a day ago', () async {
      final eve = await server.join('Eve', ago: Duration.zero);
      clock.pass(const Duration(hours: 23, minutes: 59));
      await expectLater(
        eve.vote(id, on: true),
        refused(403, message: 'You can vote one day after you registered'),
      );
      clock.pass(const Duration(minutes: 1));
      expect((await eve.vote(id, on: true)).votes, 1);
      // Taking it back always works, whatever the time says.
      server.db.execute("UPDATE users SET created_at = created_at + 86400000 WHERE name = 'Eve'");
      expect((await eve.vote(id, on: false)).votes, 0);
      await expectLater(eve.vote(id, on: true), refused(403));
    });

    group('of many accounts that one person has made', () {
      late TestServer server;
      late CityFixClient ann;
      setUp(() async {
        server = TestServer(now: clock.call, behindProxy: true);
        ann = await server.join('Ann');
        await ann.send(report('1'));
        // She counts as a new account at this address too.
        clock.pass(const Duration(minutes: 15));
      });
      tearDown(() => server.close());

      Future<List<CityFixClient>> crowd(int count, String name) async => [
        for (var i = 0; i < count; i++) await server.join('$name$i', ago: Duration.zero),
      ];

      /// All vote at the same moment. Gives how often there was which answer.
      Future<Map<int, int>> vote(
        List<CityFixClient> crowd,
        String from, {
        String on = 'PUT',
      }) async {
        final counts = <int, int>{};
        for (final answer in await Future.wait([
          for (final user in crowd)
            server.ask(
              on,
              '/api/reports/$id/vote',
              token: user.token,
              headers: {'x-forwarded-for': from},
            ),
        ])) {
          counts.update(answer.statusCode, (n) => n + 1, ifAbsent: () => 1);
        }
        return counts;
      }

      Future<int> votes() async => (await ann.report(id)).votes;

      test('do not count at once: this was 30 votes in 12 seconds', () async {
        final accounts = await crowd(30, 'Fake');
        expect(await vote(accounts, '10.0.0.1'), {403: 30});
        expect(await votes(), 0);
      });

      test('can still be some, with patience and more addresses: it is only harder', () async {
        final accounts = await crowd(30, 'Fake');
        clock.pass(const Duration(days: 1));
        expect(await vote(accounts, '10.0.0.1'), {200: 5, 429: 25});
        expect(await votes(), 5);
        // Those that are refused take nothing away from others, and those that voted can come back.
        expect(await vote(accounts, '10.0.0.1'), {200: 5, 429: 25});
        // Another address, or another day, gives five more.
        expect(await vote(accounts, '10.0.0.2'), {200: 10, 429: 20});
        clock.pass(const Duration(days: 1));
        expect(await vote(accounts, '10.0.0.1'), {200: 15, 429: 15});
        expect(await votes(), 15);
      });

      test('do not keep the others at this address from voting', () async {
        final accounts = await crowd(20, 'New');
        final bob = await server.join('Bob');
        await vote(accounts, '10.0.0.1');
        expect(await vote([bob], '10.0.0.1'), {200: 1});
        // Whoever can't decide uses up nothing.
        for (var i = 0; i < 10; i++) {
          expect(await vote([bob], '10.0.0.1', on: 'DELETE'), {200: 1});
          expect(await vote([bob], '10.0.0.1'), {200: 1});
        }
        // And taking back what is not there gives no room for more.
        clock.pass(const Duration(hours: 24));
        expect(await vote(accounts, '10.0.0.1'), {200: 5, 429: 15});
        final others = await crowd(5, 'Other');
        expect(await vote(others, '10.0.0.1', on: 'DELETE'), {200: 5});
        expect(await vote(accounts, '10.0.0.1'), {200: 5, 429: 15});
        expect(await votes(), 6);
      });
    });
  });

  group('what staff did to a report', () {
    final id = reportId('1');
    setUp(() => ann.send(report('1')));

    test('is there with its reason, and staff see who it was', () async {
      final admin = await server.join('Ada', role: Role.admin);
      final start = clock.time;
      await mod.setStatus(id, ReportStatus.inProgress);
      clock.pass(const Duration(hours: 1));
      await mod.setStatus(id, ReportStatus.rejected, note: ' Not our road ');
      clock.pass(const Duration(hours: 1));
      final last = await admin.setStatus(id, ReportStatus.pending, note: 'It is ours after all');
      List<Object?> all(Report report) => [
        for (final c in report.changes!) (c.status, c.note, c.by, c.at.difference(start).inHours),
      ];
      final seen = [
        (ReportStatus.inProgress, null, 'Mod', 0),
        (ReportStatus.rejected, 'Not our road', 'Mod', 1),
        (ReportStatus.pending, 'It is ours after all', 'Ada', 2),
      ];
      expect(all(last), seen);
      expect(all(await mod.report(id)), seen);
      for (final user in [ann, bob]) {
        expect(all(await user.report(id)), [for (final c in seen) (c.$1, c.$2, null, c.$4)]);
      }
      // Every answer with one report has them, and no list does.
      expect((await bob.vote(id, on: true)).changes, hasLength(3));
      expect((await ann.send(report('1'))).changes, hasLength(3));
      expect((await bob.reports()).items.single.changes, isNull);

      // What was done stays when who did it goes.
      await mod.removeAccount('password of Mod');
      expect(all(await admin.report(id)), [
        for (final c in seen) (c.$1, c.$2, c.$3 == 'Mod' ? null : c.$3, c.$4),
      ]);
    });

    test('needs a reason if it is a rejection', () async {
      for (final note in [null, '', '  ', 'a' * (maxReasonLength + 1)]) {
        await expectLater(
          mod.setStatus(id, ReportStatus.rejected, note: note),
          refused(400, field: 'note'),
        );
      }
      await expectLater(
        mod.setStatus(id, ReportStatus.resolved, note: 'a' * (maxReasonLength + 1)),
        refused(400, field: 'note'),
      );
      expect((await ann.report(id)).changes, isEmpty);
      expect((await ann.report(id)).status, ReportStatus.pending);
      expect(
        (await mod.setStatus(id, ReportStatus.resolved, note: ' ')).changes!.single.note,
        isNull,
      );
    });

    test('is there once, also when it is sent twice', () async {
      await mod.setStatus(id, ReportStatus.rejected, note: 'One');
      final again = await mod.setStatus(id, ReportStatus.rejected, note: 'Two');
      expect(again.changes!.single.note, 'One');
      expect((await ann.notices()).unread, 1);
    });
  });

  group('pages', () {
    setUp(() async {
      for (var i = 0; i < 45; i++) {
        // Three come at the same time.
        await (i.isEven ? ann : bob).send(
          report('$i', at: clock.time.subtract(Duration(minutes: i ~/ 3))),
        );
        if (i % 4 == 0) await mod.vote(reportId('$i'), on: true);
        if (i % 9 == 0) await (i.isEven ? bob : ann).vote(reportId('$i'), on: true);
        if (i % 2 == 0) await mod.setStatus(reportId('$i'), ReportStatus.inProgress);
      }
    });

    test('leave nothing out, give nothing twice and are in order', () async {
      for (final sort in ReportSort.values) {
        final ids = await all(ann, sort: sort);
        expect(ids.toSet(), hasLength(45));
        expect(ids, hasLength(45));
        final reports = [for (final id in ids) await ann.report(id)];
        for (var i = 1; i < reports.length; i++) {
          final (before, after) = (reports[i - 1], reports[i]);
          if (sort == ReportSort.votes) {
            expect(before.votes, greaterThanOrEqualTo(after.votes));
            if (before.votes > after.votes) continue;
          }
          expect(before.createdAt.isBefore(after.createdAt), isFalse);
        }
        expect(await all(ann, sort: sort, mine: true), hasLength(23));
        expect(await all(ann, sort: sort, status: ReportStatus.pending), hasLength(22));
        final both = await all(ann, sort: sort, status: ReportStatus.pending, mine: true);
        expect(both, isEmpty);
      }
    });

    test('give nothing twice while others report', () async {
      var i = 100;
      final ids = await all(ann, between: () => bob.send(report('${i++}')));
      expect(ids, hasLength(45));
      expect(ids.toSet(), hasLength(45));
    });
  });
}
