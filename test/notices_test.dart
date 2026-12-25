import 'package:cityfix/data/notices.dart';
import 'package:cityfix/screens/notices_screen.dart';
import 'package:cityfix/screens/report_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';
import 'support/reports.dart';
import 'support/rows.dart';
import 'support/sizes.dart';

extension on Harness {
  Future<void> openNotices() async {
    final home = tester.element(find.byType(NavigationBar).hitTestable());
    Navigator.push(home, MaterialPageRoute<void>(builder: (_) => const NoticesScreen())).ignore();
    await settle();
  }

  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await settle();
  }
}

void main() {
  testWidgets('says what happened to the reports, newest first', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    final road = addReport(app.server);
    final lamp = addReport(app.server, description: 'Broken lamp');
    final staff = await app.server.join('Mia', role: Role.moderator);
    await staff.setStatus(road, ReportStatus.resolved);
    await staff.addComment(lamp, 'We are on our way');
    // Nobody is told what happens to the reports of others.
    addReport(app.server, description: 'Not mine');
    await app.openNotices();

    final comment = find.text('Mia commented on your report:');
    final status = find.text('Your report is now: Resolved');
    expect(find.text('“Broken lamp”'), findsOneWidget);
    expect(find.text('“Hole in the road”'), findsOneWidget);
    expect(tester.getTopLeft(comment).dy, lessThan(tester.getTopLeft(status).dy));
    expect(find.textContaining('Not mine'), findsNothing);
    expect(find.textContaining('while CityFix is open'), findsOneWidget);

    await app.tap(status);
    expect(tester.widget<ReportScreen>(find.byType(ReportScreen)).id, road);
  });

  testWidgets('says why staff deleted something, and opens what is still there', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    final ann = app.session.client;
    final mine = await ann.reportProblem('Cheap watches');
    final other = await (await app.server.join('Ben')).reportProblem('Hole');
    final comment = await ann.addComment(other.id, 'Call now');
    final staff = await app.server.join('Mia', role: Role.moderator);
    await staff.removeReport(mine.id, reason: 'Advertising');
    await staff.removeComment(comment.id, reason: 'Be kind');
    await app.openNotices();

    expect(find.text('The staff deleted your comment:'), findsOneWidget);
    expect(find.text('Staff: Be kind'), findsOneWidget);
    expect(find.text('“Cheap watches”'), findsOneWidget);
    expect(find.text('Staff: Advertising'), findsOneWidget);
    expect(find.textContaining('Mia'), findsNothing);
    await app.tap('The staff deleted your report:');
    expect(find.byType(ReportScreen), findsNothing, reason: 'there is nothing to open');
    await app.tap('The staff deleted your comment:');
    expect(tester.widget<ReportScreen>(find.byType(ReportScreen)).id, other.id);
  });

  testWidgets('to open the page marks them as read, but shows which were new', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    final id = addReport(app.server);
    final staff = await app.server.join('Mia', role: Role.moderator);
    await staff.setStatus(id, ReportStatus.inProgress);
    await app.open();
    final badge = find.descendant(of: find.byType(NavigationBar), matching: find.text('1'));
    expect(badge, findsOneWidget);

    await app.openNotices();
    expect((await app.session.client.notices()).unread, 0);
    expect(find.text('New · just now'), findsOneWidget);

    // Another one comes while the page is open.
    await staff.addComment(id, 'Done soon');
    await tester.pump(Notices.interval);
    await app.settle();
    expect(find.textContaining('New · '), findsNWidgets(2));
    expect((await app.session.client.notices()).unread, 0);

    await app.back();
    expect(badge, findsNothing);
    await app.openNotices();
    expect(find.text('Mia commented on your report:'), findsOneWidget);
    expect(find.textContaining('New · '), findsNothing);
  });

  testWidgets('says that there is nothing yet, until it is pulled', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    final id = addReport(app.server);
    await app.openNotices();
    expect(find.textContaining('Nothing yet'), findsOneWidget);
    final staff = await app.server.join('Mia', role: Role.moderator);
    await staff.setStatus(id, ReportStatus.rejected, note: 'Not our road');
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await app.settle();
    expect(find.textContaining('Nothing yet'), findsNothing);
    expect(find.text('Your report is now: Rejected'), findsOneWidget);
    expect(find.text('Staff: Not our road'), findsOneWidget);
  });

  testWidgets('says when there is no network, and goes on when there is', (tester) async {
    final app = await Harness.start(tester, name: 'Ann', offline: true);
    final id = addReport(app.server);
    await app.openNotices();
    final problem = find.textContaining("Can't reach CityFix");
    expect(problem, findsOneWidget);
    app.server.offline = false;
    final staff = await app.server.join('Mia', role: Role.moderator);
    await staff.setStatus(id, ReportStatus.resolved);
    await app.tap('Try again');
    expect(problem, findsNothing);
    expect(find.text('Your report is now: Resolved'), findsOneWidget);

    // What is known stays.
    await app.back();
    app.server.offline = true;
    await app.openNotices();
    expect(problem, findsOneWidget);
    expect(find.text('Your report is now: Resolved'), findsOneWidget);
  });

  testWidgets('says nothing of the network any more when they come by themselves', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    addReport(app.server);
    await app.openNotices();
    app.goOffline();
    await app.pull();
    expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
    app.goOnline();
    await tester.pump(Notices.interval);
    await app.settle();
    expect(find.textContaining("Can't reach CityFix"), findsNothing);
  });

  testAllSizes('fits', (tester, size, theme) async {
    final app = await Harness.start(tester, name: 'Ann', size: size, theme: theme);
    Future<void> open() async {
      final home = tester.element(find.byType(Scaffold).first);
      Navigator.push(home, MaterialPageRoute<void>(builder: (_) => const NoticesScreen())).ignore();
      await app.settle();
    }

    await open();
    expect(find.textContaining('Nothing yet'), findsOneWidget);
    await app.back();
    final id = addReport(app.server, description: 'Oberweserdampfschifffahrt ' * 60);
    final staff = await app.server.join('Mia', role: Role.admin);
    await staff.rename('Wolfeschlegel' * 6);
    for (final status in [...ReportStatus.known.skip(1), ReportStatus.pending]) {
      await staff.setStatus(id, status, note: 'Because ' * 40);
      await staff.addComment(id, 'Hello');
    }
    await open();
    app.server.offline = true;
    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await app.settle();
    expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await app.settle();
    expect(find.text('Your report is now: In progress'), findsOneWidget);
  });
}
