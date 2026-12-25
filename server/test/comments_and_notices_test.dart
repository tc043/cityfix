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
      await mod.removeComment(two.id, reason: 'Off topic');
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

    test('and reports say whether staff wrote them', () async {
      await mod.addComment(id, 'We are on it');
      await bob.addComment(id, 'Thank you');
      expect((await ann.comments(id)).items.map((c) => c.author.isStaff), [false, true]);
      await mod.send(pothole('2', at: clock.time));
      expect(
        (await ann.reports()).items.map((r) => r.author.isStaff),
        unorderedEquals([false, true]),
      );
      expect((await mod.me()).isStaff, isTrue);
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
      expect(notices.map((n) => n.kind), [NoticeKind.status, NoticeKind.comment]);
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

    test('say what staff said', () async {
      await mod.setStatus(id, ReportStatus.rejected, note: 'Not our road');
      final notice = (await ann.notices()).notices.single;
      expect((notice.kind, notice.status), (NoticeKind.status, ReportStatus.rejected));
      expect((notice.note, notice.reportId), ('Not our road', id));
    });

    test('are one for each change, also when staff change their mind', () async {
      await mod.setStatus(id, ReportStatus.rejected, note: 'Not our road');
      await mod.setStatus(id, ReportStatus.pending, note: 'It is ours after all');
      await mod.setStatus(id, ReportStatus.rejected, note: 'No, it is not');
      expect((await ann.notices()).notices.map((n) => (n.status, n.note)), [
        (ReportStatus.rejected, 'No, it is not'),
        (ReportStatus.pending, 'It is ours after all'),
        (ReportStatus.rejected, 'Not our road'),
      ]);
    });

    test('say that staff removed a report, and are all that is left of it', () async {
      await bob.addComment(id, 'I fell into it');
      await mod.setStatus(id, ReportStatus.inProgress);
      for (final reason in [null, ' ', 'a' * (maxReasonLength + 1)]) {
        await expectLater(mod.removeReport(id, reason: reason), refused(400, field: 'reason'));
      }
      await mod.removeReport(id, reason: ' This is not a pothole ');
      final (:notices, :unread, flagged: _) = await ann.notices();
      final notice = notices.single;
      expect((unread, notice.kind, notice.read), (1, NoticeKind.reportRemoved, false));
      expect((notice.text, notice.note), ('Pothole 1', 'This is not a pothole'));
      expect((notice.reportId, notice.status, notice.commentBy), (null, null, null));
      // Bob only commented on it.
      expect((await bob.notices()).notices, isEmpty);
      // It can come again, as after any removal.
      await ann.send(pothole('1', at: clock.time));
      expect((await ann.notices()).unread, 1);
    });

    test('say that staff removed a comment, and stay when the report goes', () async {
      final comment = await bob.addComment(id, 'Buy my watches');
      for (final reason in [null, ' ']) {
        await expectLater(
          mod.removeComment(comment.id, reason: reason),
          refused(400, field: 'reason'),
        );
      }
      await mod.removeComment(comment.id, reason: 'This is an advertisement');
      Future<Notice> notice() async => (await bob.notices()).notices.single;
      expect((await notice()).kind, NoticeKind.commentRemoved);
      expect((await notice()).text, 'Buy my watches');
      expect((await notice()).note, 'This is an advertisement');
      expect((await notice()).reportId, id);
      expect((await ann.notices()).notices, isEmpty, reason: 'the comment is gone');

      // There is nothing to open while others can't see the report, or when it is gone.
      await mod.setStatus(id, ReportStatus.rejected, note: 'No');
      expect((await notice()).reportId, isNull);
      await mod.setStatus(id, ReportStatus.pending);
      expect((await notice()).reportId, id);
      await ann.removeReport(id);
      expect((await notice()).reportId, isNull);
      expect((await notice()).text, 'Buy my watches');
      expect((await bob.notices()).unread, 1);
    });

    test('do not come from what people do to their own', () async {
      final comment = await bob.addComment(id, 'Oops');
      await bob.removeComment(comment.id);
      await ann.removeReport(id);
      // Staff need no reason for their own either.
      await mod.send(pothole('2', at: clock.time));
      await mod.removeComment((await mod.addComment(reportId('2'), 'Oops')).id);
      await mod.removeReport(reportId('2'));
      expect(server.count('notices'), 0);
    });

    test('come to staff like to everyone, when another one removes what they wrote', () async {
      final ada = await server.join('Ada', role: Role.admin);
      await mod.send(pothole('2', at: clock.time));
      final comment = await ada.addComment(reportId('2'), 'Is this true?');
      // It is on their own report, and still that of somebody else.
      await expectLater(mod.removeComment(comment.id), refused(400, field: 'reason'));
      await mod.removeComment(comment.id, reason: 'It is');
      expect((await ada.notices()).notices.single.note, 'It is');
      await expectLater(ada.removeReport(reportId('2')), refused(400, field: 'reason'));
      await ada.removeReport(reportId('2'), reason: 'It is not');
      expect((await mod.notices()).notices.single.kind, NoticeKind.reportRemoved);
      expect((await ada.notices()).notices.single.reportId, isNull);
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
