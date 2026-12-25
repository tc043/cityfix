import 'dart:async';

import 'package:cityfix/data/notices.dart';
import 'package:cityfix/screens/blocked_screen.dart';
import 'package:cityfix/screens/notices_screen.dart';
import 'package:cityfix/screens/report_screen.dart';
import 'package:cityfix/widgets/report_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/contrast.dart';
import 'support/harness.dart';
import 'support/reports.dart';
import 'support/sizes.dart';
import 'support/unsteady_server.dart';

/// The menu of the comment with this text.
Finder menuOf(String text) => find.descendant(
  of: find.ancestor(of: find.text(text), matching: find.byType(Row)).first,
  matching: find.byTooltip(RegExp('^More about the comment of ')),
);

/// The menu of the report whose page is open.
final reportMenu = find.descendant(of: find.byType(AppBar), matching: find.byTooltip('More'));

Finder button(String label) => find.widgetWithText(FilledButton, label);
bool isOn(WidgetTester tester, String label) =>
    tester.widget<FilledButton>(button(label)).onPressed != null;

extension on Harness {
  /// Opens a menu and chooses what blocks somebody, up to the question.
  Future<void> block(Finder menu, String name) async {
    await tap(menu);
    await tap('Block $name');
  }

  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await settle();
  }

  List<(String, Object?, Object?)> get flags => [
    for (final row in server.db.select('SELECT reason, comment_id, note FROM flags ORDER BY id'))
      (row['reason'] as String, row['comment_id'], row['note']),
  ];
}

void main() {
  // A tap that hits nothing would make a test pass that should not.
  setUpAll(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDownAll(() => WidgetController.hitTestWarningShouldBeFatal = false);

  group('Reporting to the staff', () {
    testWidgets('works for a report and for a comment', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final ben = await app.server.join('Ben');
      final report = await ben.reportProblem('Hole');
      final comment = await ben.addComment(report.id, 'Buy my watches');
      await app.openPage(ReportScreen(id: report.id));

      await app.tap(menuOf('Buy my watches'));
      await app.tap('Report to staff');
      expect(isOn(tester, 'Send'), isFalse, reason: 'no reason is chosen yet');
      await app.tap('It is advertising or spam');
      await app.tap(button('Send'));
      expect(find.text('Thank you. The staff will look at it.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(app.flags, [('spam', comment.id, null)]);

      await app.tap(reportMenu);
      await app.tap('Report to staff');
      await app.tap('It shows something private');
      await app.type('Your note', '  A number plate ');
      await app.tap(button('Send'));
      expect(app.flags.last, ('private', null, 'A number plate'));
    });

    testWidgets('needs a note if it is for another reason', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final report = await (await app.server.join('Ben')).reportProblem('Hole');
      await app.openPage(ReportScreen(id: report.id));
      await app.tap(reportMenu);
      await app.tap('Report to staff');
      await app.tap('Something else');
      await app.type('Your note', ' ');
      await app.tap(button('Send'));
      expect(find.text('Please say why'), findsOneWidget);
      expect(app.server.requests['POST /api/flags'], isNull);
      await app.type('Your note', 'It is a joke');
      expect(find.text('Please say why'), findsNothing);
      await app.tap(button('Send'));
      expect(app.flags, [('other', null, 'It is a joke')]);
    });

    testWidgets('keeps the note without a network, and sends once', (tester) async {
      final server = UnsteadyServer();
      final app = await Harness.start(tester, name: 'Ann', server: server);
      final report = await (await server.join('Ben')).reportProblem('Hole');
      await app.openPage(ReportScreen(id: report.id));
      await app.tap(reportMenu);
      await app.tap('Report to staff');
      await app.tap('Something else');
      await app.type('Your note', 'It is a joke');
      app.goOffline();
      await app.tap(button('Send'));
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
      expect(find.text('It is a joke'), findsOneWidget);
      // What is typed is not lost by a tap next to the dialog either.
      await tester.tapAt(const Offset(5, 5));
      await app.settle();
      expect(find.text('Leave this page?'), findsOneWidget);
      await app.tap(find.text('Cancel').last);
      // Nor by the button.
      await app.tap('Cancel');
      expect(find.text('Leave this page?'), findsOneWidget);
      await app.tap(find.text('Cancel').last);
      expect(find.text('It is a joke'), findsOneWidget);

      app.goOnline();
      final answer = server.late['/flag'] = Completer();
      await tester.ensureVisible(button('Send'));
      await tester.tap(button('Send'));
      await tester.pump();
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
      expect(
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Cancel')).onPressed,
        isNull,
      );
      answer.complete();
      await app.settle();
      expect(app.flags, hasLength(1));
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('can not be left before it is known whether it worked', (tester) async {
      final server = UnsteadyServer();
      final app = await Harness.start(tester, name: 'Ann', server: server);
      final report = await (await server.join('Ben')).reportProblem('Hole');
      await app.openPage(ReportScreen(id: report.id));
      await app.tap(reportMenu);
      await app.tap('Report to staff');
      await app.tap('It is advertising or spam');
      server.lost = '/flag';
      final answer = server.late['/flag'] = Completer();
      await tester.tap(button('Send'));
      await tester.pump();
      await tester.tapAt(const Offset(5, 5));
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(seconds: 1));
      answer.complete();
      await app.settle();
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
    });

    testWidgets('of what is gone says so, and the page behind closes', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final ben = await app.server.join('Ben');
      final report = await ben.reportProblem('Hole');
      await app.openPage(ReportScreen(id: report.id));
      await app.tap(reportMenu);
      await app.tap('Report to staff');
      await app.tap('It is advertising or spam');
      await ben.removeReport(report.id);
      await app.tap(button('Send'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(ReportScreen), findsNothing);
      expect(find.text('This report is no longer there'), findsOneWidget);
    });

    testWidgets('is not for what the user wrote', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final report = await app.session.client.reportProblem('Hole');
      await app.session.client.addComment(report.id, 'Mine');
      await app.openPage(ReportScreen(id: report.id));
      expect(find.text('Mine'), findsOneWidget);
      expect(find.byTooltip(RegExp('^More')), findsNothing);
    });
  });

  group('To block somebody', () {
    testWidgets('takes their reports from the lists and the map, after a question', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final eve = await app.server.join('Eve');
      await eve.reportProblem('From Eve');
      await (await app.server.join('Ben')).reportProblem('From Ben');
      await app.tap(find.byIcon(Icons.map));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.bySemanticsLabel('2 reports'), findsOneWidget);
      await app.tap('Reports');
      await app.tap('From Eve');

      await app.block(reportMenu, 'Eve');
      expect(find.textContaining('You will no longer see their reports'), findsOneWidget);
      await app.tap('Cancel');
      expect(find.byType(ReportScreen), findsOneWidget);
      expect(await app.session.client.blocked(), isEmpty);

      await app.block(reportMenu, 'Eve');
      await app.tap(button('Block'));
      expect(find.byType(ReportScreen), findsNothing);
      expect(find.text('Eve is blocked'), findsOneWidget);
      expect(find.text('From Eve'), findsNothing);
      expect(find.text('From Ben'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await app.tap(find.byIcon(Icons.map));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.bySemanticsLabel('2 reports'), findsNothing);
      expect(find.bySemanticsLabel('Report, Pending'), findsOneWidget);
    });

    testWidgets('takes their comments from a report of somebody else', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final ben = await app.server.join('Ben');
      final eve = await app.server.join('Eve');
      final report = await ben.reportProblem('Hole');
      await eve.addComment(report.id, 'From Eve');
      await ben.addComment(report.id, 'From Ben');
      await app.openPage(ReportScreen(id: report.id));
      expect(find.text('Comments (2)'), findsOneWidget);
      await app.block(menuOf('From Eve'), 'Eve');
      await app.tap(button('Block'));
      expect(find.byType(ReportScreen), findsOneWidget);
      expect(find.text('From Eve'), findsNothing);
      expect(find.text('From Ben'), findsOneWidget);
      expect(find.text('Comments (1)'), findsOneWidget);
    });

    testWidgets('closes their report also from one of their comments on it', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final eve = await app.server.join('Eve');
      final report = await eve.reportProblem('Hole');
      await eve.addComment(report.id, 'And another one');
      await app.openPage(ReportScreen(id: report.id));
      await app.block(menuOf('And another one'), 'Eve');
      await app.tap(button('Block'));
      expect(find.byType(ReportScreen), findsNothing);
      expect(find.text('Eve is blocked'), findsOneWidget);
    });

    testWidgets('takes the notices of them at once', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final eve = await app.server.join('Eve');
      final report = await app.session.client.reportProblem('Hole');
      await eve.addComment(report.id, 'From Eve');
      await app.openPage(const NoticesScreen());
      const notice = 'Eve commented on your report:';
      await app.tap(notice);
      await app.scrollTo(find.text('From Eve'));
      await app.block(menuOf('From Eve'), 'Eve');
      await app.tap(button('Block'));
      await app.back();
      expect(find.byType(NoticesScreen), findsOneWidget);
      expect(find.text(notice), findsNothing);
    });

    testWidgets('takes the number of new notices at once', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final eve = await app.server.join('Eve');
      final report = await app.session.client.reportProblem('Hole');
      await eve.addComment(report.id, 'From Eve');
      await app.open();
      expect(app.read<Notices>().unread, 1);
      await app.openPage(ReportScreen(id: report.id));
      await app.scrollTo(find.text('From Eve'));
      await app.block(menuOf('From Eve'), 'Eve');
      await app.tap(button('Block'));
      expect(app.read<Notices>().unread, 0);
    });

    testWidgets('takes their reports from what the phone keeps', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final report = await (await app.server.join('Eve')).reportProblem('From Eve');
      await (await app.server.join('Ben')).reportProblem('From Ben');
      await app.tap('Reports');
      expect(app.store.seen, hasLength(2));
      // The list is not open now, so it does not load again by itself.
      await app.open();
      await app.openPage(ReportScreen(id: report.id));
      await app.block(reportMenu, 'Eve');
      await app.tap(button('Block'));
      app.goOffline();
      await app.tap(find.text('Reports').last);
      expect(find.text('From Ben'), findsOneWidget);
      expect(find.text('From Eve'), findsNothing);
    });

    testWidgets('changes nothing without a network', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final report = await (await app.server.join('Eve')).reportProblem('From Eve');
      await app.tap('Reports');
      await app.openPage(ReportScreen(id: report.id));
      app.goOffline();
      await app.block(reportMenu, 'Eve');
      await app.tap(button('Block'));
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
      expect(find.byType(ReportScreen), findsOneWidget);
      expect(app.store.seen, hasLength(1));
    });

    testWidgets('who has gone meanwhile is no problem', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final eve = await app.server.join('Eve');
      await eve.reportProblem('From Eve');
      await app.tap('Reports');
      await app.tap('From Eve');
      await app.block(reportMenu, 'Eve');
      await eve.removeAccount('password of Eve');
      await app.tap(button('Block'));
      expect(find.text('Eve is blocked'), findsOneWidget);
      expect(find.byType(ReportCard), findsNothing);
    });

    testWidgets('is not for staff, and nobody blocks them', (tester) async {
      final server = TestServer();
      final report = await (await server.join('Mia', role: Role.moderator)).reportProblem('Hole');
      final app = await Harness.start(tester, name: 'Ann', server: server);
      await app.openPage(ReportScreen(id: report.id));
      await app.tap(reportMenu);
      expect(find.text('Report to staff'), findsOneWidget);
      expect(find.textContaining('Block'), findsNothing);
    });

    testWidgets('is nothing that staff can do', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      final report = await (await app.server.join('Ben')).reportProblem('Hole');
      await app.openPage(ReportScreen(id: report.id));
      await app.tap(reportMenu);
      expect(find.text('Report to staff'), findsOneWidget);
      expect(find.textContaining('Block'), findsNothing);
      await app.back();
      await app.back();
      await app.tap('Profile');
      expect(find.text('Rules and privacy'), findsOneWidget);
      expect(find.text('Blocked people'), findsNothing);
    });

    testAllSizes('fits, also with a long name', (tester, size, theme) async {
      final server = TestServer();
      final eve = await server.join('Eve');
      await eve.rename(longName);
      final report = await eve.reportProblem('Hole');
      final staff = await server.join('Mia', role: Role.moderator);
      await staff.rename('Mia $longName');
      await staff.addComment(report.id, 'Tomorrow');
      final app = await Harness.start(
        tester,
        name: 'Ann',
        server: server,
        size: size,
        theme: theme,
      );
      await app.openPage(ReportScreen(id: report.id));
      await app.scrollTo(find.text('Tomorrow'));
      expect(find.text('Staff'), findsOneWidget);
      expectReadable(tester);
      await app.tap(reportMenu);
      await app.tap('Report to staff');
      await app.tap('Something else');
      await app.tap(button('Send'));
      expect(find.text('Please say why').hitTestable(), findsOneWidget);
      await app.tap('Cancel');
      await app.tap(reportMenu);
      await app.tap(find.textContaining('Block Maximiliana'));
      await app.tap(button('Block'));
      await app.openPage(const BlockedScreen());
      expect(find.text('Unblock').hitTestable(), findsOneWidget);
      await app.tap('Unblock');
      expect(find.textContaining('You have blocked nobody'), findsOneWidget);
    });
  });

  group('The blocked people', () {
    testWidgets('are in the profile, and can come back', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final eve = await app.server.join('Eve');
      await eve.reportProblem('From Eve');
      await app.session.client.block((await eve.me()).id);
      await app.tap('Reports');
      expect(find.text('From Eve'), findsNothing);
      await app.tap('Profile');
      await app.tap('Blocked people');
      expect(find.text('Eve'), findsOneWidget);
      expect(find.bySemanticsLabel('Unblock Eve'), findsOneWidget);
      app.goOffline();
      await app.tap('Unblock');
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
      expect(find.text('Eve'), findsOneWidget);
      app.goOnline();
      await app.tap('Unblock');
      expect(find.text('Eve'), findsNothing);
      expect(find.text('Eve is no longer blocked'), findsOneWidget);
      expect(find.textContaining('You have blocked nobody'), findsOneWidget);
      await app.back();
      await app.tap('Reports');
      expect(find.text('From Eve'), findsOneWidget);
    });

    testWidgets('can be loaded again', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      app.goOffline();
      await app.openPage(const BlockedScreen());
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
      app.goOnline();
      await app.tap('Try again');
      expect(find.textContaining('You have blocked nobody'), findsOneWidget);
    });
  });

  testWidgets('Staff have a mark at their comments, others not', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    final report = await app.session.client.reportProblem('Hole');
    await (await app.server.join('Mia', role: Role.moderator)).addComment(report.id, 'Tomorrow');
    await (await app.server.join('Staff')).addComment(report.id, 'Never');
    await app.openPage(ReportScreen(id: report.id));
    Finder mark(String text) => find.descendant(
      of: find.ancestor(of: find.text(text), matching: find.byType(Row)).first,
      matching: find.byIcon(Icons.verified_user),
    );
    await app.scrollTo(find.text('Tomorrow'));
    expect(mark('Tomorrow'), findsOneWidget);
    expect(find.text('Never'), findsOneWidget);
    expect(mark('Never'), findsNothing);
  });
}
