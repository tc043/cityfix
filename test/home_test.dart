import 'package:cityfix/screens/home_screen.dart';
import 'package:cityfix/screens/map_tab.dart';
import 'package:cityfix/screens/overview_tab.dart';
import 'package:cityfix/screens/report_form_screen.dart';
import 'package:cityfix/widgets/messages.dart';
import 'package:cityfix/widgets/report_card.dart';
import 'package:cityfix/widgets/report_list.dart';
import 'package:cityfix/widgets/vote_button.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';
import 'support/reports.dart';
import 'support/rows.dart';
import 'support/sizes.dart';

Finder tab(String name) => find
    .descendant(
      of: find.byWidgetPredicate((widget) => widget is NavigationBar || widget is NavigationRail),
      matching: find.text(name),
    )
    .hitTestable();

double scrolled(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: find.byType(OverviewTab), matching: find.byType(Scrollable)).first,
    )
    .position
    .pixels;

Future<void> scrollDown(WidgetTester tester) async {
  await tester.drag(
    find.descendant(of: find.byType(OverviewTab), matching: find.byType(Scrollable)).first,
    const Offset(0, -150),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the tabs keep their place', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    addReport(app.server);
    await app.open();
    await app.tap('Year');
    await scrollDown(tester);
    final place = scrolled(tester);
    expect(place, greaterThan(100));
    for (final name in ['Reports', 'Map', 'Profile', 'Home']) {
      await app.tap(tab(name));
    }
    expect(scrolled(tester), place);
    expect(find.textContaining('365 days'), findsOneWidget);
  });

  testWidgets('back goes to the first tab, and then out', (tester) async {
    var left = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'SystemNavigator.pop') left = true;
      return null;
    });
    final app = await Harness.start(tester, name: 'Ann');
    await app.tap(tab('Map'));
    expect(find.byType(OverviewTab), findsNothing);
    await tester.binding.handlePopRoute();
    await app.settle();
    expect(find.byType(OverviewTab), findsOneWidget);
    expect(left, isFalse);
    await tester.binding.handlePopRoute();
    expect(left, isTrue);
  });

  testWidgets('a wide screen has the tabs at the side, and keeps them when turned', (tester) async {
    final app = await Harness.start(tester, name: 'Ann', size: const Size(360, 640));
    addReport(app.server);
    await app.open();
    expect(find.byType(NavigationRail), findsNothing);
    await app.tap('Month');
    final place = scrolled(tester);
    expect(place, greaterThan(100));
    tester.view.physicalSize = const Size(640, 360);
    await app.settle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(scrolled(tester), place);
    await app.tap(tab('Map'));
    expect(find.byType(MapTab), findsOneWidget);
    tester.view.physicalSize = const Size(360, 640);
    await app.settle();
    expect(find.byType(MapTab), findsOneWidget);
    await app.tap(tab('Home'));
    expect(find.textContaining('30 days'), findsOneWidget);
  });

  testWidgets('leaves room for the keyboard and the edges once, not twice', (tester) async {
    final app = await Harness.start(tester, name: 'Ann', size: const Size(360, 640));
    addTearDown(tester.view.reset);
    tester.view.padding = const FakeViewPadding(left: 30, bottom: 20);
    MediaQueryData inside() => MediaQuery.of(tester.element(find.byType(OverviewTab)));
    await app.settle();
    expect(inside().padding.bottom, 0, reason: 'the bar is there');
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    await app.settle();
    expect(inside().viewInsets.bottom, 0);
    expect(tester.getRect(find.byType(OverviewTab)).bottom, lessThanOrEqualTo(640 - 200));

    tester.view.physicalSize = const Size(640, 360);
    await app.settle();
    expect(inside().viewInsets.bottom, 0);
    expect(inside().padding.left, 0, reason: 'the rail is there');
    final tab = tester.getRect(find.byType(OverviewTab));
    expect(tab.bottom, 360 - 200);
    expect(tab.left, tester.getRect(find.byType(NavigationRail)).right);
  });

  testWidgets('opens the form for a new report', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await Harness.start(tester, name: 'Ann');
    expect(
      tester.getSemantics(find.text('Report a problem')),
      isSemantics(label: 'Report a problem', tooltip: '', isButton: true),
    );
    semantics.dispose();
    await app.tap('Report a problem');
    expect(find.byType(ReportFormScreen), findsOneWidget);
  });

  testWidgets('a message never covers the button for a new report', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    for (final tab in ['Home', 'Reports']) {
      await app.tap(find.widgetWithText(NavigationDestination, tab));
      showMessage(tester.element(find.byType(NavigationBar)), 'Something to read');
      await app.settle();
      final message = tester.getRect(find.byType(SnackBar));
      final button = tester.getRect(find.byType(FloatingActionButton));
      expect(message.overlaps(button), isFalse, reason: tab);
      ScaffoldMessenger.of(tester.element(find.byType(NavigationBar))).removeCurrentSnackBar();
      await app.settle();
    }
  });

  testWidgets('a mouse can pull down to load again', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    await app.tap(find.widgetWithText(NavigationDestination, 'Reports'));
    await (await app.server.join('Ben')).reportProblem('Came later');
    final list = find.byType(ReportList);
    await tester.drag(list, const Offset(0, 400), kind: PointerDeviceKind.mouse);
    await app.settle();
    expect(find.text('Came later'), findsOneWidget);
  });

  testWidgets('a wide screen has a button to load each page again', (tester) async {
    final app = await Harness.start(tester, name: 'Ann', size: const Size(1280, 800));
    final ben = await app.server.join('Ben');
    final button = find.byTooltip('Refresh');
    await app.tap(button);
    expect(app.server.requests['GET /api/stats'], 2);

    await app.tap(tab('Reports'));
    final report = await app.session.client.reportProblem('Came later');
    await app.tap(button);
    await app.tap('Came later');
    await ben.addComment(report.id, 'I saw it too');
    await app.tap(button);
    expect(find.text('Comments (1)'), findsOneWidget);
    expect(find.text('I saw it too'), findsOneWidget);
    await tester.pageBack();
    await app.settle();

    await app.tap(tab('Profile'));
    await app.session.client.reportProblem('From another phone');
    await app.tap(button);
    expect(find.text('From another phone'), findsOneWidget);
    await app.tap('Notices');
    await ben.addComment(report.id, 'It is worse now');
    await app.tap(button);
    expect(find.textContaining('Ben commented'), findsNWidgets(2));

    await app.show(size: const Size(390, 844));
    expect(button, findsNothing);
  });

  testWidgets('the keyboard goes through the tabs first, and then through the page', (
    tester,
  ) async {
    final app = await Harness.start(tester, name: 'Ann', size: const Size(1280, 800));
    final rail = tester.getRect(find.byType(NavigationRail));
    final inRail = <bool>[];
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await app.settle();
      inRail.add(rail.contains(FocusManager.instance.primaryFocus!.rect.center));
    }
    expect(inRail, [true, true, true, true, false, false]);
  });

  testWidgets('a look around the tabs asks the server a handful of times', (tester) async {
    final server = TestServer();
    await server.join('Ben');
    for (var i = 0; i < 100; i++) {
      addReport(server, latitude: 3.1 + i / 1000);
    }
    server.requests.clear();
    final app = await Harness.start(tester, name: 'Ann', server: server);
    for (final name in ['Reports', 'Map', 'Profile', 'Home', 'Reports', 'Map', 'Home']) {
      await app.tap(tab(name));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
    }
    expect(server.requests['GET /api/stats'], 1);
    expect(server.requests['GET /api/pins'], 1);
    final photos = server.requests.keys.where((request) => request.startsWith('GET /photos'));
    final all = server.requests.values.fold(0, (sum, n) => sum + n) - photos.length;
    expect(all, lessThanOrEqualTo(12), reason: '${server.requests}');
  });

  testWidgets('a change asks only for what it changed', (tester) async {
    final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
    await app.server.join('Ben');
    for (var i = 0; i < 60; i++) {
      addReport(
        app.server,
        at: DateTime.now().subtract(Duration(minutes: i)),
        description: 'No. $i.',
      );
    }
    for (final name in ['Map', 'Profile', 'Reports']) {
      await app.tap(tab(name));
    }
    await app.scrollTo(find.text('No. 50.'));
    final requests = app.server.requests;
    final report = find.ancestor(of: find.text('No. 50.'), matching: find.byType(ReportCard));

    requests.clear();
    await app.tap(find.descendant(of: report, matching: find.byTooltip('Vote for this')));
    expect(requests.values, [1], reason: 'the vote');

    await app.tap('No. 50.');
    requests.clear();
    await app.type('Write a comment', 'Me too');
    await app.tap(find.byTooltip('Send'));
    expect(requests.values, [1], reason: 'the comment');

    requests.clear();
    await app.tap('Change status');
    await app.tap(find.widgetWithText(MenuItemButton, 'Resolved'));
    await app.tap('Save');
    expect(requests.keys.skip(1), unorderedEquals(['GET /api/stats', 'GET /api/pins']));
    await tester.pageBack();
    await app.settle();
    for (final now in ['Resolved', '1']) {
      expect(find.descendant(of: report, matching: find.text(now)), findsWidgets);
    }
  });

  testWidgets('a tab loads again when it is old, and keeps its place', (tester) async {
    addTearDown(() => HomeScreen.oldAfter = const Duration(minutes: 1));
    final app = await Harness.start(tester, name: 'Ann');
    final cleo = await app.server.join('Cleo');
    await app.server.join('Ben');
    late String id;
    for (var i = 0; i < 45; i++) {
      final last = addReport(
        app.server,
        at: DateTime.now().subtract(Duration(minutes: i)),
        description: 'No. $i.',
      );
      if (i == 30) id = last;
    }
    await app.tap(tab('Reports'));
    final report = find.text('No. 30.');
    await app.scrollTo(report);
    final place = tester.getTopLeft(report);
    await cleo.vote(id, on: true);
    final votes = find.descendant(
      of: find.ancestor(of: report, matching: find.byType(ReportCard)),
      matching: find.descendant(of: find.byType(VoteButton), matching: find.text('1')),
    );
    await app.tap(tab('Home'));
    await app.tap(tab('Reports'));
    expect(votes, findsNothing, reason: 'it is not a minute old');
    HomeScreen.oldAfter = Duration.zero;
    await app.tap(tab('Home'));
    await app.tap(tab('Reports'));
    expect(votes, findsOneWidget);
    expect(tester.getTopLeft(report), place);
  });

  testWidgets('loads again after it was out of sight for long', (tester) async {
    addTearDown(() => HomeScreen.oldAfter = const Duration(minutes: 1));
    final app = await Harness.start(tester, name: 'Ann');
    Future<void> leaveAndComeBack() async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await app.settle();
    }

    await leaveAndComeBack();
    expect(app.server.requests['GET /api/stats'], 1);
    HomeScreen.oldAfter = Duration.zero;
    await leaveAndComeBack();
    expect(app.server.requests['GET /api/stats'], 2);
  });

  testAllSizes('every tab fits', (tester, size, theme) async {
    final app = await Harness.start(tester, name: 'Ann', size: size, theme: theme);
    for (final name in ['Reports', 'Map', 'Profile', 'Home']) {
      final button = find.descendant(
        of: find.byWidgetPredicate((widget) => widget is NavigationBar || widget is NavigationRail),
        matching: find.text(name),
      );
      await tester.ensureVisible(button);
      await app.settle();
      await app.tap(button);
    }
    expect(find.byType(OverviewTab), findsOneWidget);
  });
}
