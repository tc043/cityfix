import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:cityfix/data/outbox.dart';
import 'package:cityfix/data/report_events.dart';
import 'package:cityfix/screens/login_screen.dart';
import 'package:cityfix/screens/report_form_screen.dart';
import 'package:cityfix/screens/report_screen.dart';
import 'package:cityfix/widgets/problem.dart';
import 'package:cityfix/widgets/report_card.dart';
import 'package:cityfix/widgets/report_list.dart';
import 'package:cityfix/widgets/report_photo.dart';
import 'package:cityfix/widgets/status_chip.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';
import 'support/reports.dart';
import 'support/sizes.dart';
import 'support/unsteady_server.dart';

/// Problem 1 is the oldest.
Future<List<Report>> addReports(CityFixClient user, int count) async {
  final now = DateTime.now();
  return [
    for (var i = 1; i <= count; i++)
      await user.reportProblem('Problem $i', at: now.subtract(Duration(minutes: count - i))),
  ];
}

/// The descriptions in the list from top to bottom, as far as they are built.
List<String> shown(WidgetTester tester) => [
  for (final card in tester.widgetList<ReportCard>(find.byType(ReportCard)))
    card.report.description,
];

Finder voteButton(String count) => find.descendant(
  of: find.byTooltip(RegExp('Vote for this|Take back your vote')),
  matching: find.text(count),
);

void main() {
  group('The list', () {
    testAllSizes('fits', (tester, size, theme) async {
      final server = TestServer();
      final other = await server.join('Max');
      await other.rename(longName);
      final harness = await Harness.start(
        tester,
        name: 'Ann',
        server: server,
        size: size,
        theme: theme,
      );
      await harness.tap('Reports');
      expect(find.text('Nothing has been reported yet.'), findsOneWidget);
      await other.reportProblem(longText, address: longText, photo: onePixel);
      final report = await other.reportProblem('Short', photo: onePixel);
      await (await server.join('Cleo')).vote(report.id, on: true);
      await harness.pull();
      await harness.scrollTo(find.textContaining('very deep hole'));
      expect(find.textContaining('very deep hole'), findsWidgets);
      harness.server.offline = true;
      await harness.pull();
      expect(find.textContaining('may be out of date'), findsOneWidget);
      await harness.tap('Resolved');
      await harness.scrollTo(find.text('Try again'));
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
    });

    testWidgets('a screen reader finds the card and its two buttons, each by its name', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final harness = await Harness.start(tester, name: 'Ann');
      await addReports(await harness.server.join('Ben'), 1);
      await harness.tap('Reports');
      final card = tester.getSemantics(find.text('Problem 1')).getSemanticsData();
      expect(card.label, startsWith('Pending'));
      expect(card.tooltip, isEmpty);
      expect(card.flagsCollection.isToggled, Tristate.none);
      SemanticsNode named(String tooltip) =>
          find.semantics.byPredicate((node) => node.tooltip == tooltip).evaluate().single;
      expect(
        named('Vote for this'),
        isSemantics(label: '0', isButton: true, hasToggledState: true, hasTapAction: true),
      );
      expect(named('Comments'), isSemantics(label: '0', isButton: true, hasTapAction: true));
      semantics.dispose();
    });

    testWidgets('goes on to the last of 45 reports, each once', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await addReports(await harness.server.join('Ben'), 45);
      await harness.tap('Reports');
      final seen = <String>{};
      for (var i = 0; i < 100 && !seen.contains('Problem 1'); i++) {
        seen.addAll(shown(tester));
        await tester.drag(find.byType(ReportList), const Offset(0, -400));
        await harness.settle();
      }
      expect(seen, {for (var i = 45; i >= 1; i--) 'Problem $i'});
      expect(harness.server.requests['GET /api/reports'], 3);
    });

    testWidgets('fills a screen that is higher than a page', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann', size: const Size(800, 6000));
      await addReports(await harness.server.join('Ben'), 45);
      await harness.tap('Reports');
      expect(shown(tester).length, greaterThan(20));
    });

    testWidgets('can be pulled when it is empty', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await harness.tap('Reports');
      await addReports(await harness.server.join('Ben'), 1);
      await harness.pull();
      expect(shown(tester), ['Problem 1']);
    });

    testWidgets('keeps what is loaded when it can not load again or go on', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final ben = await harness.server.join('Ben');
      await addReports(ben, 30);
      await harness.tap('Reports');
      harness.server.offline = true;
      await harness.pull();
      expect(find.textContaining('may be out of date'), findsOneWidget);
      expect(find.text('Problem 30'), findsOneWidget);
      await harness.scrollTo(find.text('Problem 11'));
      await harness.scrollTo(find.text('Try again'));
      harness.server.offline = false;
      await harness.tap('Try again');
      await harness.scrollTo(find.text('Problem 1'));
    });

    testWidgets('stays where it is when something changes', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final reports = await addReports(await harness.server.join('Ben'), 45);
      await harness.tap('Reports');
      await harness.scrollTo(find.text('Problem 20'));
      final before = tester.getTopLeft(find.text('Problem 20'));
      await (await harness.server.join('Cleo')).vote(reports[19].id, on: true);
      harness.read<ReportEvents>().changed();
      await harness.settle();
      expect(tester.getTopLeft(find.text('Problem 20')), before);
      final card = find.ancestor(of: find.text('Problem 20'), matching: find.byType(ReportCard));
      expect(find.descendant(of: card, matching: voteButton('1')), findsOneWidget);
    });

    testWidgets('filters by status and sorts by votes', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final ben = await harness.server.join('Ben');
      final staff = await harness.server.join('Mo', role: Role.moderator);
      final reports = await addReports(ben, 5);
      await staff.setStatus(reports[0].id, ReportStatus.inProgress);
      await staff.setStatus(reports[1].id, ReportStatus.resolved);
      await staff.setStatus(reports[2].id, ReportStatus.rejected, note: 'No');
      await staff.vote(reports[3].id, on: true);
      await harness.tap('Reports');
      expect(shown(tester), ['Problem 5', 'Problem 4', 'Problem 2', 'Problem 1']);
      await harness.tap(find.byTooltip('Sort'));
      await harness.tap(find.widgetWithText(CheckedPopupMenuItem<ReportSort>, 'Most votes first'));
      expect(shown(tester), ['Problem 4', 'Problem 5', 'Problem 2', 'Problem 1']);
      await harness.tap(find.widgetWithText(ChoiceChip, 'In progress'));
      expect(shown(tester), ['Problem 1']);
      await harness.tap(find.widgetWithText(ChoiceChip, 'Resolved'));
      expect(shown(tester), ['Problem 2']);
      await harness.tap(find.widgetWithText(ChoiceChip, 'Pending'));
      expect(shown(tester), ['Problem 4', 'Problem 5']);
      await harness.tap(find.widgetWithText(ChoiceChip, 'My rejected'));
      expect(find.text('No reports are rejected.'), findsOneWidget);
    });

    testWidgets('follows a report to another status and back', (tester) async {
      final harness = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      await addReports(await harness.server.join('Ben'), 3);
      Future<void> change(String status) async {
        await harness.tap('Change status');
        await harness.tap(find.widgetWithText(MenuItemButton, status));
        if (status == 'Rejected') await harness.type('Reason', 'Not our road');
        await harness.tap('Save');
      }

      await harness.tap('Reports');
      await harness.tap(find.widgetWithText(ChoiceChip, 'Pending'));
      await harness.tap('Problem 2');
      harness.server.requests.clear();
      await change('Resolved');
      expect(harness.server.requests['GET /api/reports'], null);
      await tester.pageBack();
      await harness.settle();
      expect(shown(tester), ['Problem 3', 'Problem 1']);

      await harness.tap(find.widgetWithText(ChoiceChip, 'All'));
      await harness.tap('Problem 2');
      await change('Rejected');
      await tester.pageBack();
      await harness.settle();
      expect(shown(tester), ['Problem 3', 'Problem 1'], reason: 'All is without the rejected');

      await harness.tap(find.widgetWithText(ChoiceChip, 'Pending'));
      await harness.tap('Problem 3');
      await change('Resolved');
      await change('Pending');
      await tester.pageBack();
      await harness.settle();
      expect(shown(tester), ['Problem 3', 'Problem 1'], reason: 'it was a mistake');
    });

    testWidgets('by votes does not jump after a vote, but when it loads again', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final ben = await harness.server.join('Ben');
      final reports = await addReports(ben, 2);
      final cleo = await harness.server.join('Cleo');
      await cleo.vote(reports[1].id, on: true);
      await cleo.vote(reports[0].id, on: true);
      await harness.tap('Reports');
      await harness.tap(find.byTooltip('Sort'));
      await harness.tap(find.widgetWithText(CheckedPopupMenuItem<ReportSort>, 'Most votes first'));
      expect(shown(tester), ['Problem 2', 'Problem 1']);
      await harness.tap(voteButton('1').last);
      expect(voteButton('2'), findsOneWidget);
      expect(shown(tester), ['Problem 2', 'Problem 1']);
      await harness.pull();
      expect(shown(tester), ['Problem 1', 'Problem 2']);
    });

    testWidgets('has a report once that lost a vote between two pages', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final ben = await harness.server.join('Ben');
      final reports = await addReports(ben, 25);
      final cleo = await harness.server.join('Cleo');
      await cleo.vote(reports[0].id, on: true);
      await harness.tap('Reports');
      await harness.tap(find.byTooltip('Sort'));
      await harness.tap(find.widgetWithText(CheckedPopupMenuItem<ReportSort>, 'Most votes first'));
      expect(shown(tester).first, 'Problem 1');
      harness.server.requests.clear();
      await cleo.vote(reports[0].id, on: false);
      await harness.scrollTo(find.text('Problem 2'));
      await tester.drag(find.byType(ReportList), const Offset(0, -600));
      await harness.settle();
      expect(harness.server.requests['GET /api/reports'], 1);
      expect(shown(tester).last, 'Problem 2');
    });

    testWidgets('shows staff the rejected reports of others', (tester) async {
      final harness = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      final reports = await addReports(await harness.server.join('Ben'), 2);
      await harness.session.client.setStatus(reports[0].id, ReportStatus.rejected, note: 'No');
      await harness.tap('Reports');
      await harness.tap(find.widgetWithText(ChoiceChip, 'Rejected'));
      expect(shown(tester), ['Problem 1']);
    });

    testWidgets('does not show a late answer to an old question', (tester) async {
      final server = UnsteadyServer();
      final harness = await Harness.start(tester, name: 'Ann', server: server);
      final reports = await addReports(await server.join('Ben'), 3);
      await (await server.join(
        'Mo',
        role: Role.moderator,
      )).setStatus(reports[0].id, ReportStatus.resolved);
      await harness.tap('Reports');
      final wait = server.late['status=pending'] = Completer();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Pending'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await harness.tap(find.widgetWithText(ChoiceChip, 'Resolved'));
      expect(shown(tester), ['Problem 1']);
      wait.complete();
      await harness.settle();
      expect(shown(tester), ['Problem 1']);
    });

    testWidgets('shows the last reports without a network, and says so', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await addReports(await harness.server.join('Ben'), 2);
      await harness.tap('Reports');
      harness.server.offline = true;
      await harness.open();
      await harness.tap('Reports');
      expect(shown(tester), ['Problem 2', 'Problem 1']);
      expect(find.textContaining('may be out of date'), findsOneWidget);
      // They are not the answer to anything else.
      await harness.tap(find.widgetWithText(ChoiceChip, 'Pending'));
      expect(shown(tester), isEmpty);
      await harness.tap(find.widgetWithText(ChoiceChip, 'All'));
      harness.server.offline = false;
      await harness.tap('Try again');
      expect(shown(tester), ['Problem 2', 'Problem 1']);
      expect(find.textContaining('may be out of date'), findsNothing);
    });

    testWidgets('asks for one page after a restart, however far one had scrolled', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await addReports(await harness.server.join('Ben'), 45);
      await harness.tap('Reports');
      await harness.scrollTo(find.text('Problem 1'));
      expect(harness.server.requests['GET /api/reports'], 3);
      harness.server.requests.clear();
      await harness.open();
      await harness.tap(find.widgetWithText(NavigationDestination, 'Reports'));
      expect(harness.server.requests['GET /api/reports'], 1);
      await harness.scrollTo(find.text('Problem 1'));
    });

    testWidgets('opens the form', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await harness.tap('Reports');
      await harness.tap(find.byType(FloatingActionButton));
      expect(find.byType(ReportFormScreen), findsOneWidget);
    });
  });

  group("One's own reports", () {
    const page = Scaffold(body: ReportList(mine: true, header: Text('About me')));

    testWidgets('are there, also the rejected ones', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final mine = await addReports(harness.session.client, 2);
      await (await harness.server.join('Ben')).reportProblem('Not mine');
      final staff = await harness.server.join('Mo', role: Role.moderator);
      await staff.setStatus(mine[0].id, ReportStatus.rejected, note: 'No');
      await harness.openPage(page);
      expect(find.text('About me'), findsOneWidget);
      expect(shown(tester), ['Problem 2', 'Problem 1']);
      expect(find.widgetWithText(StatusChip, 'Rejected'), findsOneWidget);
    });

    testWidgets('stay in the list with any status', (tester) async {
      final harness = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      await addReports(harness.session.client, 2);
      await harness.openPage(page);
      await harness.tap('Problem 1');
      await harness.tap('Change status');
      await harness.tap(find.widgetWithText(MenuItemButton, 'Rejected'));
      await harness.type('Reason', 'Not our road');
      await harness.tap('Save');
      await tester.pageBack();
      await harness.settle();
      expect(shown(tester), ['Problem 2', 'Problem 1']);
      expect(find.widgetWithText(StatusChip, 'Rejected'), findsOneWidget);
    });

    testWidgets('that wait are on top, and can be removed', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann', offline: true);
      final outbox = harness.read<Outbox>();
      for (final name in ['First', 'Second']) {
        await outbox.send(
          NewReport(
            id: '$name-0123456789abcdef',
            description: name,
            latitude: 3.1,
            longitude: 101.6,
            createdAt: DateTime.now(),
            photo: onePixel,
          ),
        );
      }
      await harness.openPage(page);
      expect(find.text('Waiting to be sent'), findsNWidgets(2));
      // Their photos are not decoded again whenever the list is.
      ImageProvider photo() => tester.widget<Image>(find.byType(Image).first).image;
      final before = photo();
      harness.read<ReportEvents>().changed();
      await harness.settle();
      expect(
        await photo().obtainKey(ImageConfiguration.empty),
        await before.obtainKey(ImageConfiguration.empty),
      );
      expect(find.text('First'), findsOneWidget);
      expect(find.text('3.10000, 101.60000'), findsNWidgets(2));
      await harness.tap(find.byTooltip('Remove this report'));
      await harness.tap('Cancel');
      expect(find.text('First'), findsOneWidget);
      await harness.tap(find.byTooltip('Remove this report'));
      await harness.tap('Remove');
      expect(find.text('First'), findsNothing);
      expect(outbox.waiting.single.description, 'Second');
      // A pull sends the other one.
      harness.server.offline = false;
      await harness.pull();
      expect(find.text('Waiting to be sent'), findsNothing);
      expect(shown(tester), ['Second']);
    });

    testWidgets('that the server refuses say why', (tester) async {
      final server = UnsteadyServer();
      final harness = await Harness.start(tester, name: 'Ann', server: server, offline: true);
      final outbox = harness.read<Outbox>();
      await outbox.send(
        NewReport(
          id: '0123456789abcdef',
          description: 'Hole',
          latitude: 3.1,
          longitude: 101.6,
          createdAt: DateTime.now(),
        ),
      );
      await harness.openPage(page);
      server
        ..offline = false
        ..refused = 'PUT';
      await harness.pull();
      expect(find.text('Not accepted: Not today'), findsOneWidget);
      expect(find.text('Waiting to be sent'), findsNothing);
      await harness.tap(find.byTooltip('Remove this report'));
      await harness.tap('Remove');
      expect(find.text('Hole'), findsNothing);
    });

    testWidgets('that are being sent say so, and can not be removed then', (tester) async {
      final server = UnsteadyServer();
      final harness = await Harness.start(tester, name: 'Ann', server: server, offline: true);
      final outbox = harness.read<Outbox>();
      await outbox.send(
        NewReport(
          id: '0123456789abcdef',
          description: 'Hole',
          latitude: 3.1,
          longitude: 101.6,
          createdAt: DateTime.now(),
        ),
      );
      await harness.openPage(page);
      final remove = find.widgetWithIcon(IconButton, Icons.delete_outline);
      await harness.tap(remove);
      // The user is still thinking when it is sent, and nobody may see it after that.
      server.offline = false;
      final late = server.late['PUT'] = Completer<void>();
      unawaited(outbox.sendWaiting());
      await tester.pump();
      expect(find.text('Being sent…'), findsOneWidget);
      expect(tester.widget<IconButton>(remove).onPressed, isNull);
      await harness.tap('Remove');
      expect(find.text('Hole'), findsNothing);
      server.refused = 'DELETE';
      late.complete();
      await harness.settle();
      expect(find.textContaining('could not be removed'), findsOneWidget);
      // It is in the list like any other.
      expect(shown(tester), ['Hole']);
    });

    testWidgets('are there once when only the answer got lost', (tester) async {
      final server = UnsteadyServer();
      final harness = await Harness.start(tester, name: 'Ann', server: server);
      server.lost = 'PUT';
      final outbox = harness.read<Outbox>();
      await outbox.send(
        NewReport(
          id: '0123456789abcdef',
          description: 'Hole',
          latitude: 3.1,
          longitude: 101.6,
          createdAt: DateTime.now(),
        ),
      );
      expect(outbox.waiting, hasLength(1));
      await harness.openPage(page);
      expect(find.text('Hole'), findsOneWidget);
      expect(find.text('Waiting to be sent'), findsNothing);
    });

    testAllSizes('fit', (tester, size, theme) async {
      final harness = await Harness.start(
        tester,
        name: 'Ann',
        size: size,
        theme: theme,
        offline: true,
      );
      await harness.read<Outbox>().send(
        NewReport(
          id: '0123456789abcdef',
          description: longText,
          latitude: 3.1,
          longitude: 101.6,
          address: longText,
          createdAt: DateTime.now(),
          photo: onePixel,
        ),
      );
      await harness.openPage(page);
      await harness.scrollTo(find.text('Try again'));
      harness.server.offline = false;
      await harness.tap('Try again');
      expect(find.byType(ReportCard), findsNothing);
    });
  });

  group('A vote on a card', () {
    testWidgets('counts at once, and can be taken back', (tester) async {
      final server = UnsteadyServer();
      final harness = await Harness.start(tester, name: 'Ann', server: server);
      final [report] = await addReports(await server.join('Ben'), 1);
      await harness.tap('Reports');
      final wait = server.late['/vote'] = Completer();
      await tester.tap(find.byTooltip('Vote for this'));
      await tester.pump();
      expect(voteButton('1'), findsOneWidget);
      // Off until the answer is there, so that a second tap does nothing.
      await tester.tap(find.byTooltip('Take back your vote'));
      wait.complete();
      server.late.clear();
      await harness.settle();
      expect(voteButton('1'), findsOneWidget);
      expect((await harness.session.client.report(report.id)).voted, isTrue);
      await harness.tap(find.byTooltip('Take back your vote'));
      expect(voteButton('0'), findsOneWidget);
      expect((await harness.session.client.report(report.id)).voted, isFalse);
    });

    testWidgets('that is answered late takes nothing back', (tester) async {
      final server = UnsteadyServer();
      final harness = await Harness.start(tester, name: 'Mo', role: Role.moderator, server: server);
      final [report] = await addReports(await server.join('Ben'), 1);
      await harness.openPage(ReportScreen(id: report.id));
      final vote = server.late['/vote'] = Completer();
      await harness.tap('0 votes');
      await harness.type('Write a comment', 'Me too');
      await harness.tap(find.byTooltip('Send'));
      vote.complete();
      await harness.settle();
      expect(find.text('1 vote'), findsOneWidget);
      expect(find.text('Comments (1)'), findsOneWidget);

      // Nor does another status, if the page has loaded again meanwhile.
      final status = server.late['/status'] = Completer();
      await harness.tap('Change status');
      await harness.tap(find.widgetWithText(MenuItemButton, 'Resolved'));
      await tester.tap(find.text('Save'));
      await tester.pump();
      await (await server.join('Cleo')).vote(report.id, on: true);
      harness.read<ReportEvents>().changed();
      await tester.pump(const Duration(seconds: 1));
      status.complete();
      await harness.settle();
      expect(find.text('2 votes'), findsOneWidget);
      expect(find.widgetWithText(StatusChip, 'Resolved'), findsOneWidget);
    });

    testWidgets('that is answered after its page was left takes nothing back', (tester) async {
      final server = UnsteadyServer();
      final harness = await Harness.start(tester, name: 'Mo', role: Role.moderator, server: server);
      final [report] = await addReports(await server.join('Ben'), 1);
      Future<void> vote() => harness.tap(find.textContaining(' vote'));
      Future<void> setStatus(String status) async {
        await harness.tap('Change status');
        await harness.tap(find.widgetWithText(MenuItemButton, status));
        await harness.tap('Save');
      }

      // Neither another vote nor another status.
      for (final (second, votes, status) in [
        (vote, '0 votes', 'Pending'),
        (() => setStatus('Resolved'), '1 vote', 'Resolved'),
      ]) {
        await harness.openPage(ReportScreen(id: report.id));
        final answer = server.late['/vote'] = Completer();
        await vote();
        await tester.pageBack();
        await harness.settle();
        server.late.clear();
        await harness.openPage(ReportScreen(id: report.id));
        await second();
        answer.complete();
        await harness.settle();
        expect(find.text(votes), findsOneWidget);
        expect(find.widgetWithText(StatusChip, status), findsOneWidget);
        await tester.pageBack();
        await harness.settle();
      }
    });

    testWidgets('goes back without a network, and says why', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await addReports(await harness.server.join('Ben'), 1);
      await harness.tap('Reports');
      harness.server.offline = true;
      await harness.tap(find.byTooltip('Vote for this'));
      expect(voteButton('0'), findsOneWidget);
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
    });

    testWidgets('on a report that is gone says so and drops it', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final ben = await harness.server.join('Ben');
      final reports = await addReports(ben, 2);
      await harness.tap('Reports');
      await ben.removeReport(reports[1].id);
      await harness.tap(find.byTooltip('Vote for this'));
      expect(find.text('This report is no longer there'), findsOneWidget);
      expect(shown(tester), ['Problem 1']);
    });

    testWidgets('is not for the own report, whose button says so', (tester) async {
      final semantics = tester.ensureSemantics();
      final harness = await Harness.start(tester, name: 'Ann');
      final [report] = await addReports(harness.session.client, 1);
      await (await harness.server.join('Ben')).vote(report.id, on: true);
      await harness.tap('Reports');
      const why = "You can't vote for your own report";
      expect(
        find.semantics.byPredicate((node) => node.tooltip == why).evaluate().single,
        isSemantics(label: '1', isButton: true, hasToggledState: false, hasTapAction: true),
      );
      await harness.tap(find.byTooltip(why));
      expect(find.widgetWithText(SnackBar, why), findsOneWidget);
      expect(find.byType(ReportScreen), findsNothing);
      expect(harness.server.requests['PUT /api/reports/${report.id}/vote'], 1);
      expect(find.descendant(of: find.byTooltip(why), matching: find.text('1')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('that the server refuses goes back, and says why', (tester) async {
      final harness = await Harness.start(tester);
      await addReports(await harness.server.join('Ben'), 1);
      await harness.server.join('Ann', ago: const Duration(hours: 23));
      await harness.type('Email', 'ann@example.org');
      await harness.type('Password', 'password of Ann');
      await harness.tap(find.widgetWithText(FilledButton, 'Log in'));
      await harness.tap(find.text('Reports').last);
      await harness.tap(find.byTooltip('Vote for this'));
      expect(find.text('You can vote one day after you registered'), findsOneWidget);
      expect(voteButton('0'), findsOneWidget);
    });

    testWidgets('adds to those of others', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final [report] = await addReports(await harness.server.join('Ben'), 1);
      await harness.tap('Reports');
      for (final name in ['Cleo', 'Dan']) {
        await (await harness.server.join(name)).vote(report.id, on: true);
      }
      await harness.tap(find.byTooltip('Vote for this'));
      expect(voteButton('3'), findsOneWidget);
    });
  });

  group('A report', () {
    testAllSizes('fits', (tester, size, theme) async {
      final server = TestServer();
      final other = await server.join('Max');
      await other.rename(longName);
      final harness = await Harness.start(
        tester,
        name: 'Mo',
        role: Role.admin,
        server: server,
        size: size,
        theme: theme,
      );
      final report = await other.reportProblem(longText, address: longText, photo: onePixel);
      await harness.session.client.setStatus(report.id, ReportStatus.resolved);
      await harness.openPage(ReportScreen(id: report.id, report: report));
      expect(find.textContaining('Resolved · '), findsOneWidget);
      server.offline = true;
      await harness.pull();
      expect(find.textContaining('may be out of date'), findsOneWidget);
      await harness.scrollTo(find.byType(FlutterMap));
      await harness.scrollTo(find.byType(ProblemLine).last);
    });

    testWidgets('opens from its card, with what is new about it', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final ben = await harness.server.join('Ben');
      final report = await ben.reportProblem(longText, address: 'Jalan Ampang', photo: onePixel);
      await harness.tap('Reports');
      await (await harness.server.join('Cleo')).vote(report.id, on: true);
      await harness.tap(find.textContaining('very deep hole'));
      expect(find.text(longText.trim()), findsOneWidget);
      expect(find.text('Jalan Ampang'), findsOneWidget);
      expect(find.text('Ben'), findsOneWidget);
      await harness.scrollTo(find.text('1 vote'));
      await harness.tap('1 vote');
      expect(find.text('2 votes'), findsOneWidget);
      await tester.pageBack();
      await harness.settle();
      expect(voteButton('2'), findsOneWidget);
    });

    testWidgets('that others have changed is new in the list too', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final [report] = await addReports(await harness.server.join('Ben'), 1);
      final staff = await harness.server.join('Mo', role: Role.moderator);
      await harness.tap('Reports');
      await staff.setStatus(report.id, ReportStatus.resolved);
      await staff.addComment(report.id, 'Done');
      await harness.tap('Problem 1');
      expect(find.text('Comments (1)'), findsOneWidget);
      await tester.pageBack();
      await harness.settle();
      expect(find.widgetWithText(StatusChip, 'Resolved'), findsOneWidget);
      expect(find.widgetWithText(TextButton, '1'), findsOneWidget);
    });

    testWidgets('shows its photo and its place in full', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final report = await harness.session.client.reportProblem('Hole', photo: onePixel);
      await harness.openPage(ReportScreen(id: report.id));
      await harness.tap(find.bySemanticsLabel('Open the photo'));
      expect(find.byType(PhotoScreen), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.pageBack();
      await harness.settle();
      await harness.tap(find.bySemanticsLabel('Open the map'));
      expect(tester.getSize(find.byType(FlutterMap)).height, greaterThan(600));
    });

    testWidgets('shows its photo as soon as there is a network again', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final report = await harness.session.client.reportProblem('Hole', photo: onePixel);
      final broken = find.byIcon(Icons.broken_image);
      await harness.tap('Reports');
      harness.goOffline();
      imageCache.clear();
      await harness.open();
      await harness.tap('Reports');
      expect(broken, findsOneWidget);
      harness.goOnline();
      await harness.pull();
      expect(broken, findsNothing);

      harness.goOffline();
      imageCache
        ..clear()
        ..clearLiveImages();
      await harness.openPage(ReportScreen(id: report.id, report: report));
      expect(broken, findsOneWidget);
      harness.goOnline();
      await harness.pull();
      expect(broken, findsNothing);
    });

    testWidgets('has a small photo in the list, and a sharp one on its page', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final photo = image.encodePng(image.Image(width: 1600, height: 1200));
      await harness.session.client.reportProblem('Hole', photo: photo);
      await harness.tap('Reports');
      List<int> widths() => [
        for (final photo in tester.widgetList<RawImage>(find.byType(RawImage))) ?photo.image?.width,
      ];
      expect(widths(), [360]);
      await harness.show(size: const Size(844, 390));
      expect(widths(), [360], reason: 'it need not come again when the phone is turned');

      await harness.tap('Hole');
      harness.goOffline();
      await harness.tap(find.bySemanticsLabel('Open the photo'));
      expect(widths(), [360], reason: 'without a network, it is better than none');
      await tester.pageBack();
      harness.goOnline();
      await harness.settle();
      await harness.tap(find.bySemanticsLabel('Open the photo'));
      expect(widths(), [1600]);
    });

    testWidgets('gets another status from staff, everywhere', (tester) async {
      final harness = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      await addReports(await harness.server.join('Ben'), 1);
      await harness.tap('Reports');
      await harness.tap('Problem 1');
      for (final status in ['In progress', 'Rejected', 'Pending', 'Resolved']) {
        await harness.tap('Change status');
        await harness.tap(find.widgetWithText(MenuItemButton, status));
        if (status == 'Rejected') await harness.type('Reason', 'Not our road');
        await harness.tap('Save');
        expect(find.widgetWithText(StatusChip, status), findsOneWidget);
      }
      await tester.pageBack();
      await harness.settle();
      expect(find.widgetWithText(StatusChip, 'Resolved'), findsOneWidget);
    });

    testWidgets('loses the buttons for staff when the user is none any more', (tester) async {
      for (final tries in ['Change status', 'Delete comment of Ben']) {
        final harness = await Harness.start(tester, name: 'Mo', role: Role.moderator);
        final ben = await harness.server.join('Ben');
        final [report] = await addReports(ben, 1);
        await ben.addComment(report.id, 'Mine');
        await harness.openPage(ReportScreen(id: report.id));
        harness.server.db.execute("UPDATE users SET role = 'user'");
        if (tries == 'Change status') {
          await harness.tap(tries);
          await harness.tap(find.widgetWithText(MenuItemButton, 'Resolved'));
          await harness.tap('Save');
        } else {
          await harness.tap(find.byTooltip(tries));
          await harness.type('Reason', 'Spam');
          await harness.tap('Delete');
        }
        expect(find.textContaining("can't do that"), findsOneWidget);
        expect(find.text('Change status'), findsNothing);
        expect(find.byTooltip('Delete this report'), findsNothing);
        expect(find.byTooltip('Delete comment of Ben'), findsNothing);
      }
    });

    testWidgets('of somebody else can not be changed or deleted', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final [report] = await addReports(await harness.server.join('Ben'), 1);
      await harness.openPage(ReportScreen(id: report.id));
      expect(find.text('Problem 1'), findsOneWidget);
      expect(find.byTooltip('Delete this report'), findsNothing);
      expect(find.text('Change status'), findsNothing);
    });

    testWidgets('of the user can be deleted, after a question', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await addReports(harness.session.client, 2);
      await harness.tap('Reports');
      await harness.tap('Problem 2');
      expect(find.text('Change status'), findsNothing);
      await harness.tap(find.byTooltip('Delete this report'));
      await harness.tap('Cancel');
      expect(find.byType(ReportScreen), findsOneWidget);
      await harness.tap(find.byTooltip('Delete this report'));
      await harness.tap('Delete');
      expect(find.byType(ReportScreen), findsNothing);
      expect(find.text('Report deleted'), findsOneWidget);
      expect(shown(tester), ['Problem 1']);
    });

    testWidgets('stays when it can not be deleted', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final [report] = await addReports(harness.session.client, 1);
      await harness.openPage(ReportScreen(id: report.id));
      harness.server.offline = true;
      await harness.tap(find.byTooltip('Delete this report'));
      await harness.tap('Delete');
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
      expect(find.byType(ReportScreen), findsOneWidget);
    });

    testWidgets('that is gone says so, goes back and leaves the list', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final ben = await harness.server.join('Ben');
      final reports = await addReports(ben, 2);
      await harness.tap('Reports');
      await ben.removeReport(reports[1].id);
      await harness.tap('Problem 2');
      expect(find.text('This report is no longer there'), findsOneWidget);
      expect(find.byType(ReportScreen), findsNothing);
      expect(shown(tester), ['Problem 1']);
    });

    testWidgets('that goes while something is open above it closes both', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final [report] = await addReports(harness.session.client, 1);
      await harness.tap('Reports');
      await harness.tap('Problem 1');
      await harness.tap(find.byTooltip('Delete this report'));
      await harness.session.client.removeReport(report.id);
      harness.read<ReportEvents>().changed();
      await harness.settle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(ReportScreen), findsNothing);
      expect(find.byType(ReportList), findsOneWidget);
    });

    // While the page slides away, there is nothing left of it to close.
    for (final deletes in [true, false]) {
      testWidgets('that goes while the user goes back closes only its page: '
          '${deletes ? 'deleted here' : 'by somebody else'}', (tester) async {
        final server = UnsteadyServer();
        final harness = await Harness.start(tester, name: 'Ann', server: server);
        final [report] = await addReports(harness.session.client, 1);
        await harness.tap('Reports');
        if (deletes) {
          await harness.tap('Problem 1');
          await harness.tap(find.byTooltip('Delete this report'));
        } else {
          await harness.session.client.removeReport(report.id);
        }
        final wait =
            server.late['${deletes ? 'DELETE' : 'GET'} ${TestServer.address}/api/reports/'] =
                Completer();
        await tester.tap(find.text(deletes ? 'Delete' : 'Problem 1'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pageBack();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(ReportScreen), findsOneWidget, reason: 'it is on its way out');
        wait.complete();
        await harness.settle();
        expect(find.byType(ReportScreen), findsNothing);
        expect(find.byType(ReportList), findsOneWidget);
        expect(shown(tester), isEmpty);
      });
    }

    testWidgets('that goes while the login is above it leaves the login there', (tester) async {
      final server = UnsteadyServer();
      final harness = await Harness.start(tester, name: 'Ann', server: server);
      final [report] = await addReports(harness.session.client, 1);
      await harness.tap('Reports');
      await harness.session.client.removeReport(report.id);
      final wait = server.late['GET ${TestServer.address}/api/reports/'] = Completer();
      await tester.tap(find.text('Problem 1'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      server.db.execute('DELETE FROM sessions');
      await harness.session.refresh();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      wait.complete();
      await harness.settle();
      expect(find.byType(LoginScreen), findsOneWidget);
      server.late.clear();
      await harness.session.login(email: 'ann@example.org', password: 'password of Ann');
      await harness.settle();
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.byType(ReportScreen), findsNothing);
      expect(find.byType(ReportList), findsOneWidget);
    });

    testWidgets('that can not be loaded can be tried again', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final [report] = await addReports(await harness.server.join('Ben'), 1);
      harness.server.offline = true;
      await harness.openPage(ReportScreen(id: report.id));
      harness.server.offline = false;
      await harness.tap('Try again');
      expect(find.text('Problem 1'), findsOneWidget);
    });
  });
}
