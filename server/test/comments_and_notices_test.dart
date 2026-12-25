import 'package:test/test.dart';

import 'support.dart';

void main() {
  final clock = Clock();
  final id = reportId('1');
  late TestServer server;
  late CityFixClient ann, bob, mod;
  setUp(() async {
    server = TestServer(now: clock.call);
    ann = await server.join('Ann');
    bob = await server.join('Bob');
    mod = await server.join('Mod', role: Role.moderator);
    await ann.send(pothole('1', at: clock.time));
  });
  tearDown(() => server.close());

  group('comments', () {
    test('are counted, newest first, and in pages', () async {
      for (var i = 0; i < 45; i++) {
        await bob.addComment(id, ' Comment $i ');
      }
      expect((await ann.report(id)).comments, 45);
      final texts = <String>[];
      String? after;
      do {
        final page = await ann.comments(id, after: after);
        texts.addAll(page.items.map((c) => c.text));
        after = page.next;
      } while (after != null);
      expect(texts, [for (var i = 44; i >= 0; i--) 'Comment $i']);
    });

    test('say who wrote them, and whether that is who asks', () async {
      final comment = await bob.addComment(id, 'I fell into it');
      expect((comment.author.name, comment.mine), ('Bob', true));
      final seen = (await ann.comments(id)).items.single;
      expect((seen.id, seen.author.name, seen.mine), (comment.id, 'Bob', false));
      expect(seen.createdAt.isAtSameMomentAs(clock.time), isTrue);
    });

    test('are removed by who wrote them and by staff', () async {
      final one = await bob.addComment(id, 'One');
      final two = await bob.addComment(id, 'Two');
      // It is a comment on their report, but not theirs.
      await expectLater(ann.removeComment(one.id), refused(403));
      await bob.removeComment(one.id);
      await expectLater(bob.removeComment(one.id), refused(404));
      await mod.removeComment(two.id);
      expect((await ann.report(id)).comments, 0);
      expect((await ann.comments(id)).items, isEmpty);
    });

    test('are added once when the answer got lost and they are sent again', () async {
      final first = await bob.addComment(id, 'Twice?');
      expect((await bob.addComment(id, ' Twice? ')).id, first.id);
      expect(server.count('notices'), 1);
      // Somebody else, another text, and the same one after something else are new.
      await ann.addComment(id, 'Twice?');
      await ann.addComment(id, 'No');
      await bob.addComment(id, 'Twice?');
      clock.time = clock.time.add(const Duration(minutes: 11));
      await bob.addComment(id, 'Twice?');
      expect((await ann.report(id)).comments, 5);
    });

    test('need a report and some text', () async {
      await expectLater(bob.addComment(id, ' \n '), refused(400, field: 'text'));
      await expectLater(bob.addComment(reportId('2'), 'Hello'), refused(404));
      await expectLater(bob.comments(reportId('2')), refused(404));
      expect(server.count('comments'), 0);
      expect(server.count('notices'), 0);
    });

    test('go with the report', () async {
      await bob.addComment(id, 'One');
      await ann.removeReport(id);
      expect(server.count('comments'), 0);
      expect(server.count('notices'), 0);
    });
  });

  group('notices', () {
    test('come from others, to who reported it', () async {
      await bob.addComment(id, 'I fell into it');
      await ann.addComment(id, 'Are you all right?');
      await mod.setStatus(id, ReportStatus.inProgress);
      await mod.setStatus(id, ReportStatus.inProgress);
      await bob.vote(id, on: true);

      final (:notices, :unread, flagged: _) = await ann.notices();
      expect(unread, 2);
      expect(notices, hasLength(2));
      expect((notices[0].status, notices[0].commentBy), (ReportStatus.inProgress, null));
      expect((notices[1].status, notices[1].commentBy), (null, 'Bob'));
      expect((notices[0].reportId, notices[0].text), (id, 'Pothole 1'));
      for (final other in [bob, mod]) {
        expect((await other.notices()).notices, isEmpty);
      }
    });

    test('do not come from what staff do to their own report', () async {
      await mod.send(pothole('2', at: clock.time));
      await mod.setStatus(reportId('2'), ReportStatus.resolved);
      expect((await mod.notices()).unread, 0);
    });

    test('are read up to the one that was seen', () async {
      for (var i = 0; i < 3; i++) {
        await bob.addComment(id, 'Comment $i');
      }
      final seen = (await ann.notices()).notices;
      await bob.readNotices(seen.first.id);
      expect((await ann.notices()).unread, 3, reason: 'they are not those of Bob');
      await ann.readNotices(seen[1].id);
      final (:notices, :unread, flagged: _) = await ann.notices();
      expect(unread, 1);
      expect(notices.map((n) => n.read), [false, true, true]);
    });

    test('there are at most 50, and all are counted', () async {
      for (var i = 0; i < 60; i++) {
        await bob.addComment(id, 'Comment $i');
      }
      final (:notices, :unread, flagged: _) = await ann.notices();
      expect((notices.length, unread), (50, 60));
      await ann.readNotices(notices.first.id);
      expect((await ann.notices()).unread, 0);
    });

    test('go with the comment', () async {
      final comment = await bob.addComment(id, 'Oops');
      await bob.removeComment(comment.id);
      expect((await ann.notices()).notices, isEmpty);
      expect((await ann.notices()).unread, 0);
    });

    test('are never left out: without one, nothing changes', () async {
      server.db.execute('''
        CREATE TRIGGER broken BEFORE INSERT ON notices BEGIN SELECT RAISE(ABORT, 'no'); END;
      ''');
      await logOf(() async {
        await expectLater(bob.addComment(id, 'Hello'), refused(500));
        await expectLater(mod.setStatus(id, ReportStatus.resolved), refused(500));
      });
      final report = await ann.report(id);
      expect((report.comments, report.status), (0, ReportStatus.pending));
    });
  });
}
