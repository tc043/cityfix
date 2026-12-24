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
      await mod.setStatus(reportId('1'), ReportStatus.rejected);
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
      await mod.removeReport(reportId('2'));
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
      await mod.setStatus(id, ReportStatus.rejected);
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

  test('a user has one vote', () async {
    await ann.send(report('1'));
    final id = reportId('1');
    await Future.wait([for (var i = 0; i < 5; i++) bob.vote(id, on: true)]);
    final voted = await ann.vote(id, on: true);
    expect((voted.votes, voted.voted), (2, true));
    await bob.vote(id, on: false);
    final again = await bob.vote(id, on: false);
    expect((again.votes, again.voted), (1, false));
    await expectLater(bob.vote(reportId('2'), on: true), refused(404));
  });

  group('pages', () {
    setUp(() async {
      for (var i = 0; i < 45; i++) {
        // Three come at the same time.
        await (i.isEven ? ann : bob).send(
          report('$i', at: clock.time.subtract(Duration(minutes: i ~/ 3))),
        );
        if (i % 4 == 0) await mod.vote(reportId('$i'), on: true);
        if (i % 9 == 0) await ann.vote(reportId('$i'), on: true);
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
