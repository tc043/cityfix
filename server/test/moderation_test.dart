import 'package:test/test.dart';

import 'support.dart';

void main() {
  final id = reportId('1');
  late Clock clock;
  late SlowPasswords passwords;
  late TestServer server;
  late CityFixClient ann, bob, eve, mod, ada;
  late String annId, bobId, eveId, modId;
  setUp(() async {
    clock = Clock();
    passwords = SlowPasswords();
    server = TestServer(now: clock.call, passwords: passwords, contact: 'help@example.org');
    ann = await server.join('Ann');
    bob = await server.join('Bob');
    eve = await server.join('Eve');
    mod = await server.join('Mod', role: Role.moderator);
    ada = await server.join('Ada', role: Role.admin);
    [annId, bobId, eveId, modId] = [
      for (final user in [ann, bob, eve, mod]) (await user.me()).id,
    ];
    await ann.send(pothole('1', at: clock.time));
  });
  tearDown(() => server.close());

  group('flags', () {
    test('are counted for each report and comment, the last one first', () async {
      final comment = await bob.addComment(id, 'Buy my watches');
      final start = clock.time;
      await bob.flag(id, reason: FlagReason.wrong, note: ' It is somewhere else ');
      clock.pass(const Duration(minutes: 1));
      await ann.flag(id, comment: comment.id, reason: FlagReason.spam);
      clock.pass(const Duration(minutes: 1));
      await eve.flag(id, reason: FlagReason.wrong, note: 'There is no hole');
      await mod.flag(id, reason: FlagReason.spam);

      for (final staff in [mod, ada]) {
        expect((await staff.notices()).flagged, 2);
        final [first, second] = (await staff.flagged()).items;
        expect((first.report.id, first.comment), (id, null));
        expect(first.reasons, {FlagReason.wrong: 2, FlagReason.spam: 1});
        expect(first.notes, ['There is no hole', 'It is somewhere else']);
        expect(first.at.difference(start).inMinutes, 2);
        expect(first.report.changes, isNull);
        expect((second.report.id, second.comment!.id), (id, comment.id));
        expect((second.comment!.text, second.comment!.author.name), ('Buy my watches', 'Bob'));
        expect(second.reasons, {FlagReason.spam: 1});
        expect(second.notes, isEmpty);
      }
    });

    test('are for staff only', () async {
      await bob.flag(id, reason: FlagReason.spam);
      await expectLater(ann.flagged(), refused(403));
      await expectLater(ann.dismissFlags(id), refused(403));
      const app = {apiHeader: '$apiVersion'};
      final answer = await server.ask('GET', '/api/notices', token: ann.token, headers: app);
      expect(answer.body, isNot(contains('flagged')));
      expect((await mod.notices()).flagged, 1);
    });

    test('are one of each user, and the last one counts', () async {
      final comment = (await bob.addComment(id, 'Hello')).id;
      for (final about in [null, comment]) {
        await eve.flag(id, comment: about, reason: FlagReason.spam, note: 'One');
        await eve.flag(id, comment: about, reason: FlagReason.private);
        await eve.flag(id, comment: about, reason: FlagReason.other, note: 'Two');
      }
      expect(server.count('flags'), 2);
      for (final flagged in (await mod.flagged()).items) {
        expect(flagged.reasons, {FlagReason.other: 1});
        expect(flagged.notes, ['Two']);
      }
    });

    test('need a reason, and "other" a note', () async {
      for (final note in [null, ' ']) {
        await expectLater(
          bob.flag(id, reason: FlagReason.other, note: note),
          refused(400, field: 'note'),
        );
      }
      await expectLater(
        bob.flag(id, reason: FlagReason.spam, note: 'a' * (maxReasonLength + 1)),
        refused(400, field: 'note'),
      );
      Future<int> flag(Json body) async =>
          (await server.ask('POST', '/api/flags', token: bob.token, body: body)).statusCode;
      expect(await flag({'report': id}), 400);
      expect(await flag({'report': id, 'reason': 'boring'}), 400);
      expect(await flag({'reason': 'spam'}), 400);
      expect(await flag({'report': id, 'reason': 'spam', 'comment': '1'}), 400);
      expect(server.count('flags'), 0);
      expect(await flag({'report': id, 'reason': 'spam', 'note': ''}), 200);
    });

    test('are only about what the user can see', () async {
      await bob.send(pothole('2', at: clock.time));
      final comment = (await bob.addComment(reportId('2'), 'Hello')).id;
      await expectLater(eve.flag(reportId('3'), reason: FlagReason.spam), refused(404));
      await expectLater(eve.flag(id, comment: comment, reason: FlagReason.spam), refused(404));
      await expectLater(eve.flag(id, comment: 99, reason: FlagReason.spam), refused(404));
      await mod.setStatus(reportId('2'), ReportStatus.rejected, note: 'No');
      await expectLater(eve.flag(reportId('2'), reason: FlagReason.spam), refused(404));
      await expectLater(
        eve.flag(reportId('2'), comment: comment, reason: FlagReason.spam),
        refused(404),
      );
      expect(server.count('flags'), 0);
      // Whoever blocks somebody first can still tell the staff.
      await eve.block(annId);
      await eve.flag(id, reason: FlagReason.spam);
    });

    test('go when staff find nothing wrong, and with what they are about', () async {
      final comments = [for (var i = 0; i < 3; i++) (await bob.addComment(id, 'Hello $i')).id];
      for (final user in [bob, eve]) {
        await user.flag(id, reason: FlagReason.spam);
        for (final comment in comments) {
          await user.flag(id, comment: comment, reason: FlagReason.spam);
        }
      }
      Future<List<int?>> left() async => [
        for (final flagged in (await mod.flagged()).items) flagged.comment?.id,
      ];
      expect(await left(), [...comments.reversed, null]);
      await mod.dismissFlags(id);
      expect(await left(), comments.reversed);
      await mod.dismissFlags(id, comment: comments[0]);
      expect(await left(), [comments[2], comments[1]]);
      await mod.removeComment(comments[1], reason: 'No');
      expect(await left(), [comments[2]]);
      expect((await mod.notices()).flagged, 1);
      await ann.removeReport(id);
      expect(await left(), isEmpty);
      expect((await mod.notices()).flagged, 0);
      // Somebody else was quicker.
      await mod.dismissFlags(id);
    });

    test('come in pages of 20', () async {
      final ids = <int>[];
      for (var i = 0; i < 45; i++) {
        ids.add((await bob.addComment(id, 'Comment $i')).id);
      }
      for (var i = 0; i < 45; i++) {
        await (i.isEven ? ann : eve).flag(id, comment: ids[i], reason: FlagReason.spam);
      }
      await mod.flag(id, comment: ids.first, reason: FlagReason.spam);
      final seen = <int>[];
      String? after;
      do {
        final page = await mod.flagged(after: after);
        expect(page.items, hasLength(lessThanOrEqualTo(20)));
        seen.addAll(page.items.map((flagged) => flagged.comment!.id));
        after = page.next;
      } while (after != null);
      expect(seen, [ids.first, ...ids.skip(1).toList().reversed]);
      expect((await mod.notices()).flagged, 45);
      final wrong = await server.ask('GET', '/api/flags?after=x', token: mod.token);
      expect(wrong.statusCode, 400);
    });

    test('are at most 50 of one user in a day', () async {
      for (var i = 0; i < 50; i++) {
        await bob.flag(id, reason: FlagReason.spam);
      }
      await expectLater(bob.flag(id, reason: FlagReason.spam), refused(429));
      await eve.flag(id, reason: FlagReason.spam);
    });
  });

  group('whoever blocks somebody', () {
    final ofEve = reportId('eve');
    setUp(() async {
      await eve.send(pothole('eve', at: clock.time));
      await eve.addComment(id, 'From Eve');
      await bob.addComment(id, 'From Bob');
      await eve.addComment(id, 'From Eve again');
      await ann.block(eveId);
    });

    test('does not see their reports, and all others do', () async {
      for (final (user, seen) in [
        (ann, [id]),
        (bob, [ofEve, id]),
        (eve, [ofEve, id]),
        (mod, [ofEve, id]),
      ]) {
        for (final sort in ReportSort.values) {
          for (final status in [null, ReportStatus.pending]) {
            final reports = (await user.reports(sort: sort, status: status)).items;
            expect(reports.map((r) => r.id), unorderedEquals(seen));
          }
        }
        final pins = await user.pins(south: 3, west: 101, north: 4, east: 102);
        expect(pins.map((pin) => pin.id), unorderedEquals(seen));
      }
    });

    test('does not see their comments, nor counts them', () async {
      Future<void> sees(CityFixClient user, List<String> texts) async {
        expect((await user.comments(id)).items.map((c) => c.text), texts);
        expect((await user.report(id)).comments, texts.length);
        final inList = (await user.reports()).items.firstWhere((r) => r.id == id);
        expect(inList.comments, texts.length);
      }

      await sees(ann, ['From Bob']);
      await sees(bob, ['From Eve again', 'From Bob', 'From Eve']);
      await ann.unblock(eveId);
      await sees(ann, ['From Eve again', 'From Bob', 'From Eve']);
    });

    test('hears nothing of them until they are unblocked', () async {
      Future<void> hears(List<String> names, {required int unread}) async {
        final heard = await ann.notices();
        expect(heard.notices.map((n) => n.commentBy), names);
        expect(heard.unread, unread);
      }

      await hears(['Bob'], unread: 1);
      await eve.addComment(id, 'Are you there?');
      await hears(['Bob'], unread: 1);
      await ann.readNotices((await ann.notices()).notices.first.id);
      await hears(['Bob'], unread: 0);
      await ann.unblock(eveId);
      // Up to the one from Bob, they count as read.
      await hears(['Eve', 'Eve', 'Bob', 'Eve'], unread: 2);
    });

    test('can still open their reports, such as from a link, and gets full pages', () async {
      expect((await ann.report(ofEve)).author.name, 'Eve');
      await ann.vote(ofEve, on: true);
      for (var i = 0; i < 50; i++) {
        await (i.isEven ? eve : bob).send(pothole('more$i', at: clock.time));
        await (i.isEven ? eve : bob).addComment(ofEve, 'Comment $i');
      }
      final first = await ann.reports();
      expect(first.items, hasLength(20));
      expect((await ann.reports(after: first.next)).items, hasLength(6));
      final comments = await ann.comments(ofEve);
      expect(comments.items, hasLength(20));
      expect((await ann.comments(ofEve, after: comments.next)).items, hasLength(5));
      expect((await ann.report(ofEve)).comments, 25);
    });

    test('has a list of them, once each, by name', () async {
      await ann.block(eveId);
      await ann.block(bobId);
      await eve.setAvatar(jpeg);
      final people = await ann.blocked();
      expect(people.map((person) => (person.id, person.name)), [(bobId, 'Bob'), (eveId, 'Eve')]);
      expect(people.last.avatar, isNotNull);
      expect(await eve.blocked(), isEmpty);
      await ann.unblock(bobId);
      await ann.unblock(bobId);
      expect((await ann.blocked()).single.name, 'Eve');
    });

    test('can not be staff, nor block staff, themselves or nobody', () async {
      await expectLater(ann.block(modId), refused(403, message: "You can't block staff"));
      await expectLater(mod.block(eveId), refused(403, message: contains('Staff have to see')));
      await expectLater(ann.block(annId), refused(400));
      await expectLater(ann.block('nobody'), refused(404, message: contains('person')));
      expect(server.count('blocks'), 1);
    });

    test('sees them again when either becomes staff', () async {
      await eve.block(bobId);
      server.db.execute("UPDATE users SET role = 'moderator' WHERE name = 'Eve'");
      expect(server.count('blocks'), 0);
      expect((await ann.reports()).items, hasLength(2));
      // A user again starts without.
      server.db.execute("UPDATE users SET role = 'user' WHERE name = 'Eve'");
      expect(await eve.blocked(), isEmpty);
    });
  });

  group('suspending', () {
    late CityFixClient tablet;
    const reason = 'You advertise watches';
    setUp(() async {
      tablet = server.client();
      await tablet.login(email: 'eve@example.org', password: 'password of Eve');
      await eve.send(pothole('eve', photo: jpeg, at: clock.time));
      await eve.vote(id, on: true);
      await bob.vote(id, on: true);
      await eve.addComment(id, 'Buy my watches');
      await eve.flag(id, reason: FlagReason.spam);
      await bob.addComment(reportId('eve'), 'Really?');
      await bob.flag(reportId('eve'), reason: FlagReason.spam);
    });

    Future<void> login([String password = 'password of Eve', String? language]) =>
        (server.client()..language = language).login(email: 'eve@example.org', password: password);

    test('logs somebody out everywhere, and takes their votes and flags', () async {
      final person = await ada.suspend(eveId, reason: ' $reason ');
      expect((person.account.name, person.account.email), ('Eve', 'eve@example.org'));
      expect((person.reports, person.comments, person.suspended), (1, 1, reason));
      for (final device in [eve, tablet]) {
        await expectLater(device.me(), refused(401));
      }
      // The rest stays, and the counts are right.
      final report = await ann.report(id);
      expect((report.votes, report.comments), (1, 1));
      expect((await mod.flagged()).items.single.report.id, reportId('eve'));
      expect((await ann.reports()).items, hasLength(2));
    });

    test('is told to them, and only with the right password', () async {
      await expectLater(login('wrong'), refused(403, message: 'The email or password is wrong'));
      await ada.suspend(eveId, reason: reason);
      await expectLater(login('wrong'), refused(403, message: 'The email or password is wrong'));
      await expectLater(
        login(),
        refused(403, message: 'Your account is suspended: $reason\nQuestions? help@example.org'),
      );
      await expectLater(
        login('password of Eve', 'ms'),
        refused(403, message: startsWith('Akaun anda digantung: $reason')),
      );
      expect(server.db.select('SELECT * FROM sessions WHERE user_id = ?', [eveId]), isEmpty);
      await expectLater(server.join('Eve'), refused(409, field: 'email'));

      expect((await ada.unsuspend(eveId)).suspended, isNull);
      await login();
    });

    test('takes all that they wrote if an admin wants that', () async {
      final person = await ada.suspend(eveId, reason: reason, removeAll: true);
      expect((person.reports, person.comments, person.suspended), (0, 0, reason));
      expect((await ann.reports()).items.single.id, id);
      expect((await ann.report(id)).comments, 0);
      expect(server.count('photos'), 0);
      expect(server.count('comments'), 0, reason: 'also what others said about it');
      expect(server.count('flags'), 0);
      expect(server.count('users'), 5);
      // Also later, when they were suspended already.
      await ada.unsuspend(eveId);
      await login();
    });

    test('can not be got around by a login that is under way', () async {
      final entering = passwords.during(login, () => ada.suspend(eveId, reason: reason));
      await expectLater(entering, refused(403, message: contains(reason)));
      expect(server.db.select('SELECT * FROM sessions WHERE user_id = ?', [eveId]), isEmpty);
    });

    test('is for admins only, and not for staff', () async {
      for (final user in [ann, mod]) {
        for (final ask in <Future<void> Function()>[
          user.suspended,
          () => user.person(eveId),
          () => user.suspend(eveId, reason: reason),
          () => user.unsuspend(eveId),
        ]) {
          await expectLater(ask(), refused(403));
        }
      }
      final adaId = (await ada.me()).id;
      for (final staff in [modId, adaId]) {
        await expectLater(
          ada.suspend(staff, reason: reason, removeAll: true),
          refused(403, message: "Staff can't be suspended"),
        );
      }
      for (final ask in <Future<void> Function()>[
        () => ada.person('nobody'),
        () => ada.suspend('nobody', reason: reason),
        () => ada.unsuspend('nobody'),
      ]) {
        await expectLater(ask(), refused(404, message: contains('person')));
      }
      for (final wrong in ['', ' ', 'a' * (maxReasonLength + 1)]) {
        await expectLater(ada.suspend(eveId, reason: wrong), refused(400, field: 'reason'));
      }
      final answer = await server.ask(
        'PUT',
        '/api/people/$eveId/suspended',
        token: ada.token,
        body: {'reason': reason, 'removeAll': 'yes'},
      );
      expect(answer.statusCode, 400);
      await eve.me();
    });

    test('gives a list, the last one first', () async {
      expect(await ada.suspended(), isEmpty);
      await ada.suspend(eveId, reason: reason);
      clock.pass(const Duration(minutes: 1));
      await ada.suspend(bobId, reason: 'Rude');
      final people = await ada.suspended();
      expect(people.map((person) => (person.account.name, person.suspended, person.reports)), [
        ('Bob', 'Rude', 0),
        ('Eve', reason, 1),
      ]);
      expect((await ada.person(annId)).suspended, isNull);
    });

    test('ends when whoever has the server makes them staff', () async {
      await ada.suspend(eveId, reason: reason);
      server.db.execute("UPDATE users SET role = 'moderator' WHERE name = 'Eve'");
      await login();
      expect(await ada.suspended(), isEmpty);
    });
  });
}
