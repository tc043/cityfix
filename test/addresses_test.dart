import 'package:cityfix/screens/addresses.dart';
import 'package:cityfix/screens/home_screen.dart';
import 'package:cityfix/screens/login_screen.dart';
import 'package:cityfix/screens/map_tab.dart';
import 'package:cityfix/screens/overview_tab.dart';
import 'package:cityfix/screens/profile_tab.dart';
import 'package:cityfix/screens/report_form_screen.dart';
import 'package:cityfix/screens/report_screen.dart';
import 'package:cityfix/screens/reports_tab.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';
import 'support/reports.dart';
import 'support/rows.dart';
import 'support/sizes.dart';

/// A browser around the app, with its address bar.
class _Browser {
  _Browser(this.tester) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.navigation, (
      call,
    ) async {
      if (call.method == 'routeInformationUpdated') {
        address = (call.arguments as Map<Object?, Object?>)['uri']! as String;
      }
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.navigation,
        null,
      ),
    );
  }

  final WidgetTester tester;
  String address = '/';

  /// Starts the app at an address.
  Future<Harness> start(String address, {String? name, Role role = Role.user, TestServer? server}) {
    tester.platformDispatcher.defaultRouteNameTestValue = this.address = address;
    return Harness.start(tester, name: name, role: role, server: server);
  }

  /// Loads the app again.
  Future<void> reload(Harness app) {
    tester.platformDispatcher.defaultRouteNameTestValue = address;
    return app.open();
  }

  /// Somebody types another address while the app is open.
  Future<void> go(Harness app, String address) async {
    await tester.binding.handlePushRoute(address);
    await app.settle();
  }

  Future<void> back(Harness app) async {
    await tester.binding.handlePopRoute();
    await app.settle();
  }
}

Finder _tab(String name) => find.widgetWithText(NavigationDestination, name);

Future<void> _login(Harness app, String name) async {
  await app.type('Email', '${name.toLowerCase()}@example.org');
  await app.type('Password', 'password of $name');
  await app.tap('Log in');
}

Future<void> _endSession(Harness app) async {
  app.server.db.execute('DELETE FROM sessions');
  await app.session.refresh();
  await app.settle();
}

/// A server with a report of Ben.
Future<(TestServer, String)> _withReport() async {
  final server = TestServer();
  await server.join('Ben');
  return (server, addReport(server, description: 'Broken lamp'));
}

/// What to do when the app copies a text.
void _onCopy(WidgetTester tester, void Function(String text) copy) {
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') copy((call.arguments as Map)['text'] as String);
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
}

void main() {
  testWidgets('the address of a report shows it, with the first page below', (tester) async {
    final browser = _Browser(tester);
    final (server, id) = await _withReport();
    final app = await browser.start('/report/$id', name: 'Ann', server: server);
    expect(find.byType(ReportScreen), findsOneWidget);
    expect(find.text('Broken lamp'), findsOneWidget);
    expect(browser.address, '/report/$id');
    await browser.reload(app);
    expect(find.text('Broken lamp'), findsOneWidget);
    await browser.back(app);
    expect(find.byType(OverviewTab), findsOneWidget);
    expect(browser.address, '/');
    await browser.reload(app);
    expect(find.byType(ReportScreen, skipOffstage: false), findsNothing);
  });

  testWidgets('whoever is not logged in comes there after the login', (tester) async {
    final browser = _Browser(tester);
    final (server, id) = await _withReport();
    await server.join('Ann');
    final app = await browser.start('/report/$id', server: server);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(ReportScreen, skipOffstage: false), findsNothing);
    expect(browser.address, '/report/$id', reason: 'it is still there after a reload');
    await _login(app, 'Ann');
    expect(find.text('Broken lamp'), findsOneWidget);
    await browser.back(app);
    expect(find.byType(OverviewTab), findsOneWidget);
    expect(browser.address, '/');
  });

  testWidgets('or after registering', (tester) async {
    final browser = _Browser(tester);
    final app = await browser.start('/map');
    await app.tap('Register');
    expect(browser.address, '/map');
    await app.type('Name', 'Ann');
    await app.type('Email', 'ann@example.org');
    await app.type('Password', 'password of Ann');
    await app.type('Repeat password', 'password of Ann');
    await app.tap(find.widgetWithText(FilledButton, 'Register'));
    expect(find.byType(MapTab), findsOneWidget);
  });

  testWidgets('the next user does not come to the page of the last one', (tester) async {
    final browser = _Browser(tester);
    final (server, id) = await _withReport();
    final app = await browser.start('/report/$id', name: 'Ann', server: server);
    await app.session.logout();
    await app.settle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(browser.address, '/');
    await _login(app, 'Ben');
    expect(find.byType(OverviewTab), findsOneWidget);
    expect(find.byType(ReportScreen, skipOffstage: false), findsNothing);

    await app.tap(_tab('Profile'));
    expect(browser.address, '/profile');
    await app.session.logout();
    await app.settle();
    await _login(app, 'Ann');
    expect(find.byType(OverviewTab), findsOneWidget);
    expect(browser.address, '/');
  });

  testWidgets('nor when the server ended the session, but the same user does', (tester) async {
    final browser = _Browser(tester);
    final (server, id) = await _withReport();
    final app = await browser.start('/report/$id', name: 'Ann', server: server);
    await _endSession(app);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(browser.address, '/', reason: 'somebody else may load the page again');
    await _login(app, 'Ann');
    expect(find.text('Broken lamp'), findsOneWidget);
    expect(browser.address, '/report/$id');

    await _endSession(app);
    await _login(app, 'Ben');
    expect(find.byType(OverviewTab), findsOneWidget);
    expect(find.byType(ReportScreen, skipOffstage: false), findsNothing);
    expect(browser.address, '/');
  });

  testWidgets('the address changes with the page', (tester) async {
    final browser = _Browser(tester);
    final (server, id) = await _withReport();
    final app = await browser.start('/', name: 'Ann', server: server);
    expect(browser.address, '/');
    await app.tap(_tab('Reports'));
    expect(browser.address, '/reports');
    // And once more, since the navigator says it only if it changed.
    for (var i = 0; i < 2; i++) {
      await app.tap('Broken lamp');
      expect(browser.address, '/report/$id');
      await app.tap(find.bySemanticsLabel('Open the map'));
      expect(browser.address, '/report/$id', reason: 'the large map has no address');
      await browser.back(app);
      expect(browser.address, '/report/$id');
      await browser.back(app);
      expect(find.byType(ReportsTab), findsOneWidget);
      expect(browser.address, '/reports');
    }
    await app.tap('Report a problem');
    expect(browser.address, '/reports');
    await browser.back(app);
    await app.tap(_tab('Map'));
    expect(browser.address, '/map');
    await browser.back(app);
    expect(find.byType(OverviewTab), findsOneWidget);
    expect(browser.address, '/');

    // From the map and from a notice as well.
    await app.tap(_tab('Map'));
    await tester.pump(const Duration(milliseconds: 400));
    await app.settle();
    await app.tap(find.bySemanticsLabel('Report, Pending'));
    await app.tap('Open report');
    expect(browser.address, '/report/$id');
    await browser.back(app);
    expect(browser.address, '/map');
    final own = await app.session.client.reportProblem('Hole');
    await (await server.join('Cleo')).addComment(own.id, 'I saw it too');
    await app.tap(_tab('Profile'));
    await app.tap('Notices');
    await app.tap(find.textContaining('commented on your report'));
    expect(browser.address, '/report/${own.id}');
  });

  testWidgets('after a reload, the same tab is open', (tester) async {
    final browser = _Browser(tester);
    final app = await browser.start('/', name: 'Ann');
    for (final (name, address, page) in [
      ('Reports', '/reports', ReportsTab),
      ('Map', '/map', MapTab),
      ('Profile', '/profile', ProfileTab),
      ('Home', '/', OverviewTab),
    ]) {
      await app.tap(_tab(name));
      expect(browser.address, address);
      await browser.reload(app);
      expect(find.byType(page), findsOneWidget);
      expect(browser.address, address);
    }
  });

  testWidgets('an address that leads nowhere shows the first page', (tester) async {
    final browser = _Browser(tester);
    final app = await browser.start('/no/such/page', name: 'Ann');
    for (final nowhere in [
      ...['', 'map', '/map/', '/report', '/report/', '/report/a/b', '/report/%zz', '::', '/home'],
      '//report/abc',
    ]) {
      browser.address = nowhere;
      await browser.reload(app);
      expect(find.byType(OverviewTab), findsOneWidget, reason: nowhere);
      expect(browser.address, '/', reason: nowhere);
    }
    await app.tap(_tab('Map'));
    await browser.go(app, '/no/such/page');
    expect(find.byType(OverviewTab), findsOneWidget);
    expect(browser.address, '/');
  });

  testWidgets('a report that is gone says so, and shows the first page', (tester) async {
    final browser = _Browser(tester);
    await browser.start('/report/0123456789abcdef', name: 'Ann');
    expect(find.text('This report is no longer there'), findsOneWidget);
    expect(find.byType(OverviewTab), findsOneWidget);
    expect(browser.address, '/');
  });

  testWidgets('without a network, a report says so and waits', (tester) async {
    final browser = _Browser(tester);
    final (server, id) = await _withReport();
    final app = await browser.start('/report/$id', name: 'Ann', server: server);
    app.goOffline();
    await browser.reload(app);
    expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
    app.goOnline();
    await app.tap('Try again');
    expect(find.text('Broken lamp'), findsOneWidget);
    expect(browser.address, '/report/$id');
  });

  group('another address in the open app', () {
    testWidgets('opens a report above a form, and the form stays', (tester) async {
      final browser = _Browser(tester);
      final (server, id) = await _withReport();
      final app = await browser.start('/', name: 'Ann', server: server);
      await app.tap('Report a problem');
      await app.type('What is the problem?', 'A hole');
      await browser.go(app, '/report/$id');
      expect(find.text('Broken lamp'), findsOneWidget);
      // The button of the browser that goes forward does this.
      await browser.go(app, '/report/$id');
      await browser.back(app);
      expect(find.byType(ReportFormScreen), findsOneWidget);
      expect(find.text('A hole'), findsOneWidget);
    });

    testWidgets('closes what is above the tabs, but asks before a form is lost', (tester) async {
      final browser = _Browser(tester);
      final (server, id) = await _withReport();
      final app = await browser.start('/report/$id', name: 'Ann', server: server);
      await app.tap(find.bySemanticsLabel('Open the map'));
      await browser.go(app, '/profile');
      expect(find.byType(ProfileTab), findsOneWidget);
      expect(find.byType(ReportScreen, skipOffstage: false), findsNothing);
      expect(browser.address, '/profile');

      await browser.go(app, '/reports');
      await app.tap('Report a problem');
      await app.type('What is the problem?', 'A hole');
      await browser.go(app, '/map');
      expect(find.text('Leave this page?'), findsOneWidget);
      await app.tap('Cancel');
      expect(find.text('A hole'), findsOneWidget);
      // Also if that question is open.
      await browser.go(app, '/map');
      await browser.go(app, '/map');
      expect(find.text('Leave this page?'), findsOneWidget);
      await app.tap('Leave');
      expect(find.byType(ReportsTab), findsOneWidget);
      expect(browser.address, '/reports');
    });

    testWidgets('waits for the login', (tester) async {
      final browser = _Browser(tester);
      final (server, id) = await _withReport();
      await server.join('Ann');
      final app = await browser.start('/', server: server);
      await browser.go(app, '/report/$id');
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(browser.address, '/report/$id');
      await _login(app, 'Ann');
      expect(find.text('Broken lamp'), findsOneWidget);
    });

    testWidgets(
      'waits for the login above the pages, and is the only one that the next user sees',
      (tester) async {
        final browser = _Browser(tester);
        final (server, id) = await _withReport();
        final app = await browser.start('/', name: 'Ann', server: server);
        await app.tap('Report a problem');
        await app.type('What is the problem?', 'A hole');
        await _endSession(app);
        await browser.go(app, '/report/$id');
        expect(find.byType(LoginScreen), findsOneWidget);
        await _login(app, 'Ann');
        expect(find.text('Broken lamp'), findsOneWidget);
        await browser.back(app);
        expect(find.text('A hole'), findsOneWidget);

        await _endSession(app);
        await browser.go(app, '/map');
        await _login(app, 'Ben');
        expect(find.byType(MapTab), findsOneWidget);
        expect(find.byType(ReportFormScreen, skipOffstage: false), findsNothing);
        expect(find.byType(ReportScreen, skipOffstage: false), findsNothing);
      },
    );
  });

  testWidgets('some pages are there for everyone', (tester) async {
    publicPages['/open'] = (_) => Scaffold(appBar: AppBar(), body: const Text('Open to all'));
    addTearDown(() => publicPages.remove('/open'));
    final browser = _Browser(tester);
    final app = await browser.start('/open');
    await app.server.join('Ann');
    expect(find.text('Open to all'), findsOneWidget);
    expect(browser.address, '/open');
    await browser.back(app);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(browser.address, '/');
    await browser.go(app, '/open');
    expect(find.text('Open to all'), findsOneWidget);
    await browser.back(app);
    // A link on a page leads there too.
    Navigator.pushNamed(tester.element(find.byType(LoginScreen)), '/open').ignore();
    await app.settle();
    expect(find.text('Open to all'), findsOneWidget);
    expect(browser.address, '/open');
    await browser.back(app);
    await _login(app, 'Ann');
    expect(find.byType(OverviewTab), findsOneWidget);
    await browser.go(app, '/open');
    expect(find.text('Open to all'), findsOneWidget);
    await browser.back(app);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(browser.address, '/');
  });

  group('the link of a report', () {
    testWidgets('is copied, and leads to it', (tester) async {
      final browser = _Browser(tester);
      final (server, id) = await _withReport();
      final app = await browser.start('/reports', name: 'Ann', server: server);
      String? copied;
      _onCopy(tester, (text) => copied = text);
      await app.tap('Broken lamp');
      await app.tap(find.byTooltip('Copy link'));
      expect(find.text('Link copied'), findsOneWidget);
      expect(copied, 'http://cityfix.test/#/report/$id');
      browser.address = Uri.parse(copied!).fragment;
      await browser.reload(app);
      expect(find.byType(ReportScreen), findsOneWidget);
    });

    testAllSizes('is shown if the browser copies nothing', (tester, size, theme) async {
      final (server, id) = await _withReport();
      final app = await Harness.start(
        tester,
        name: 'Mo',
        role: Role.moderator,
        size: size,
        theme: theme,
        server: server,
      );
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async =>
            call.method == 'Clipboard.setData' ? throw PlatformException(code: 'copy_fail') : null,
      );
      await app.openPage(ReportScreen(id: id));
      await app.tap(find.byTooltip('Copy link'));
      expect(find.text('Link copied'), findsNothing);
      expect(find.text('http://cityfix.test/#/report/$id'), findsOneWidget);
      expect(find.bySemanticsLabel('http://cityfix.test/#/report/$id'), findsOneWidget);
      await app.tap('Close');
      expect(find.text('Broken lamp'), findsOneWidget);
    });
  });
}
