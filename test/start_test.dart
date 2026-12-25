import 'dart:async';
import 'dart:convert';

import 'package:cityfix/app.dart';
import 'package:cityfix/data/local_store.dart';
import 'package:cityfix/data/notices.dart';
import 'package:cityfix/data/outbox.dart';
import 'package:cityfix/data/report_events.dart';
import 'package:cityfix/data/session.dart';
import 'package:cityfix/screens/blocked_screen.dart';
import 'package:cityfix/screens/edit_profile_screen.dart';
import 'package:cityfix/screens/flagged_screen.dart';
import 'package:cityfix/screens/home_screen.dart';
import 'package:cityfix/screens/login_screen.dart';
import 'package:cityfix/screens/notices_screen.dart';
import 'package:cityfix/screens/password_screen.dart';
import 'package:cityfix/screens/person_screen.dart';
import 'package:cityfix/screens/report_form_screen.dart';
import 'package:cityfix/screens/report_screen.dart';
import 'package:cityfix/screens/suspended_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';
import 'support/network.dart';
import 'support/reports.dart';

/// A page with everything that can be open.
class _Page extends StatelessWidget {
  const _Page();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        Text('Page of ${context.watch<Session>().account?.name}'),
        TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (context) =>
                AlertDialog(title: Text('Dialog of ${context.watch<Session>().account?.name}')),
          ),
          child: const Text('Dialog'),
        ),
        TextButton(
          onPressed: () => ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Message'), duration: Duration(days: 1))),
          child: const Text('Tell'),
        ),
      ],
    ),
  );
}

NewReport _report() => NewReport(
  id: Outbox.newId(),
  description: 'Pothole',
  latitude: 3,
  longitude: 101,
  createdAt: DateTime.now(),
);

extension on Harness {
  /// The server ends the session, and the app finds out when it asks for anything.
  Future<void> endSession() async {
    server.db.execute('DELETE FROM sessions');
    await session.refresh();
    await settle();
  }

  Future<void> login(String name) async {
    await type('Email', '${name.toLowerCase()}@example.org');
    await type('Password', 'password of $name');
    await tap('Log in');
  }
}

void main() {
  testWidgets('starts with the login', (tester) async {
    await Harness.start(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('starts without a network when logged in', (tester) async {
    await Harness.start(tester, name: 'Ann', offline: true);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('shows something before the server answers', (tester) async {
    final server = TestServer();
    addTearDown(server.close);
    final ann = await server.join('Ann');
    final network = Network(server.httpClient)..before = (_) => Completer<Never>().future;
    SharedPreferences.setMockInitialValues({
      'server': '${TestServer.address}',
      'token': ann.token!,
      'account': jsonEncode((await ann.me()).toJson()),
    });
    final session = Session(await SharedPreferences.getInstance(), httpClient: network);
    await tester.pumpWidget(
      CityFixApp(session: session, store: LocalStore.inMemory(), device: FakeDevice()),
    );
    expect(find.byType(HomeScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    // The requests give up.
    await tester.pump(const Duration(minutes: 1));
  });

  group('when the session ends', () {
    Future<Harness> startWithOpenPages(WidgetTester tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      unawaited(
        Navigator.of(tester.element(find.byType(HomeScreen)))
            .push(MaterialPageRoute<void>(builder: (_) => const _Page())),
      );
      await harness.settle();
      await harness.tap('Tell');
      await harness.tap('Dialog');
      expect(find.text('Dialog of Ann'), findsOneWidget);
      return harness;
    }

    void expectOnlyLogin() {
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(HomeScreen, skipOffstage: false), findsNothing);
      expect(find.byType(_Page, skipOffstage: false), findsNothing);
      expect(find.text('Dialog of Ann', skipOffstage: false), findsNothing);
    }

    testWidgets('by the user, nothing stays open', (tester) async {
      final harness = await startWithOpenPages(tester);
      unawaited(harness.session.logout());
      await tester.pump();
      expectOnlyLogin();
      await harness.settle();
      expectOnlyLogin();
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('by the server, only the login can be seen, and the user is told', (tester) async {
      final harness = await startWithOpenPages(tester);
      await harness.endSession();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(_Page), findsNothing);
      expect(find.text('Dialog of Ann'), findsNothing);
      expect(find.text('Message'), findsNothing);
      expect(find.text('Please log in again'), findsOneWidget);
      // Nor does going back lead there.
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        calls.add(call.method);
        return null;
      });
      await tester.binding.handlePopRoute();
      await harness.settle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(calls, contains('SystemNavigator.pop'));

      await harness.login('Ann');
      expect(find.text('Dialog of Ann'), findsOneWidget);
      expect(find.byType(LoginScreen, skipOffstage: false), findsNothing);
      // And once more, also with a page above the login.
      await harness.endSession();
      await harness.tap('Register');
      await harness.session.login(email: 'ann@example.org', password: 'password of Ann');
      await harness.settle();
      expect(find.text('Dialog of Ann'), findsOneWidget);
    });

    testWidgets('by the server, nobody else gets to see what was open', (tester) async {
      final harness = await startWithOpenPages(tester);
      await harness.server.join('Bob');
      await harness.endSession();
      await harness.login('Bob');
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(_Page, skipOffstage: false), findsNothing);
      expect(find.byType(AlertDialog, skipOffstage: false), findsNothing);
      expect(find.byType(LoginScreen, skipOffstage: false), findsNothing);
    });

    testWidgets('by the server, every page waits for the user', (tester) async {
      final server = TestServer();
      final harness = await Harness.start(tester, name: 'Ann', server: server);
      final report = await harness.session.client.send(_report());
      await (await server.join('Bob')).addComment(report.id, 'I saw it too');
      for (final tab in ['Reports', 'Map', 'Profile']) {
        await harness.tap(tab);
      }
      for (final page in [
        const EditProfileScreen(),
        const PasswordScreen(),
        const NoticesScreen(),
        ReportScreen(id: report.id),
        const ReportFormScreen(),
      ]) {
        await harness.openPage(page);
      }
      await harness.endSession();
      await harness.show(size: const Size(640, 360));
      await harness.show(size: const Size(390, 844));
      await harness.leave();
      await harness.comeBack();
      harness.read<ReportEvents>().changed();
      await harness.settle();
      expect(find.byType(LoginScreen), findsOneWidget);
      await harness.login('Ann');
      expect(find.byType(ReportFormScreen), findsOneWidget);
      Future<void> back() async {
        await tester.pageBack();
        await harness.settle();
      }

      await back();
      expect(find.byType(ReportScreen), findsOneWidget);
      expect(find.text('Pothole'), findsOneWidget);
      await back();
      expect(find.textContaining('commented on your report'), findsOneWidget);
      await back();
      expect(find.byType(PasswordScreen), findsOneWidget);
      await back();
      expect(find.byType(EditProfileScreen), findsOneWidget);
      await back();
      expect(find.text('ann@example.org'), findsOneWidget);
      expect(find.textContaining('log in again'), findsNothing);
      await harness.scrollTo(find.text('Pothole'));
    });

    testWidgets('by the server, no page says so any more after the login', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final report = await harness.session.client.reportProblem('Pothole');
      void end() => harness.server.db.execute('DELETE FROM sessions');
      Future<void> comeBack() async {
        expect(find.byType(LoginScreen), findsOneWidget);
        await harness.login('Ann');
        expect(find.byType(LoginScreen), findsNothing);
        expect(find.textContaining('log in again'), findsNothing);
      }

      await harness.openPage(const NoticesScreen());
      end();
      await harness.pull();
      await comeBack();

      await harness.openPage(ReportScreen(id: report.id));
      await harness.type('Write a comment', 'Me too');
      end();
      await harness.tap(find.byTooltip('Send'));
      await comeBack();
      expect(find.text('Me too'), findsOneWidget);
      await harness.tap(find.byTooltip('Send'));
      expect(find.text('Comments (1)'), findsOneWidget);
      await tester.pageBack();
      await harness.settle();
      await tester.pageBack();
      await harness.settle();

      await harness.tap('Map');
      end();
      await harness.tap(find.bySemanticsLabel('Report, Pending'));
      await comeBack();
    });

    for (final (what, page) in [
      ('who is blocked', const BlockedScreen()),
      ('who is suspended', const SuspendedScreen()),
      ('what was reported to staff', const FlaggedScreen()),
      ('a person', null),
    ]) {
      testWidgets('by the server, $what is loaded after the login', (tester) async {
        final harness = await Harness.start(tester, name: 'Ann', role: Role.admin);
        final ben = await (await harness.server.join('Ben')).me();
        harness.server.db.execute('DELETE FROM sessions');
        await harness.openPage(page ?? PersonScreen(ben.id));
        await harness.login('Ann');
        expect(find.textContaining('log in again'), findsNothing);
      });
    }

    testWidgets('by the server, a report can be deleted after the login', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final report = await harness.session.client.reportProblem('Pothole');
      await harness.openPage(ReportScreen(id: report.id));
      await harness.tap(find.byTooltip('Delete this report'));
      await harness.endSession();
      await harness.login('Ann');
      await harness.tap('Delete');
      expect(find.text('Report deleted'), findsOneWidget);
    });

    testWidgets('with a change of the server, nothing stays open', (tester) async {
      final harness = await startWithOpenPages(tester);
      await harness.session.changeServer(Uri.parse('https://other.test'));
      await harness.settle();
      expectOnlyLogin();
    });
  });

  testWidgets('a login closes the page it came from, but its messages arrive', (tester) async {
    final harness = await Harness.start(tester);
    await harness.server.join('Ann');
    final context = tester.element(find.byType(LoginScreen));
    final messenger = ScaffoldMessenger.of(context);
    unawaited(
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Register')))),
    );
    await harness.settle();
    await harness.session.login(email: 'ann@example.org', password: 'password of Ann');
    messenger.showSnackBar(const SnackBar(content: Text('Your photo is missing')));
    await tester.pump();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Register', skipOffstage: false), findsNothing);
    await harness.settle();
    expect(find.text('Your photo is missing'), findsOneWidget);
  });

  testWidgets('a form of the login stays as it is, whatever happens around it', (tester) async {
    final harness = await Harness.start(tester);
    final login = tester.element(find.byType(LoginScreen));
    await harness.show(size: const Size(640, 360));
    await harness.show(textScale: 2);
    await harness.show(theme: ThemeMode.dark);
    await harness.session.changeServer(Uri.parse('https://other.test'));
    await harness.settle();
    await harness.leave();
    await harness.comeBack();
    harness.goOffline();
    await expectLater(
      harness.session.login(email: 'ann@example.org', password: 'password'),
      throwsA(isA<OfflineException>()),
    );
    await harness.settle();
    expect(tester.element(find.byType(LoginScreen)), same(login));
  });

  testWidgets('sees what changed while it was in the background', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    harness.goOffline();
    expect(await harness.read<Outbox>().send(_report()), isFalse);
    harness.goOnline();
    harness.server.db.execute("UPDATE users SET role = 'admin'");

    await harness.leave();
    await tester.pump(const Duration(seconds: 1));
    expect(harness.session.account!.role, Role.user);
    expect(harness.read<Outbox>().waiting, hasLength(1));

    await harness.comeBack();
    expect(harness.session.account!.role, Role.admin);
    expect(harness.read<Outbox>().waiting, isEmpty);
    expect(harness.server.db.select('SELECT * FROM reports'), hasLength(1));
  });

  testWidgets('loads again by itself when the network is back', (tester) async {
    final server = TestServer();
    await (await server.join('Bob')).send(_report());
    final harness = await Harness.start(tester, name: 'Ann', server: server, offline: true);
    await harness.tap('Reports');
    expect(find.text('Pothole'), findsNothing);
    harness.goOnline();
    await tester.pump(Notices.interval);
    await harness.settle();
    expect(find.text('Pothole'), findsOneWidget);
  });

  testWidgets('sends what waits at the start, also if no page asks for it', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann', offline: true);
    await harness.read<Outbox>().send(_report());
    harness.goOnline();
    await harness.open();
    expect(harness.server.db.select('SELECT * FROM reports'), hasLength(1));
  });

  testWidgets('shows nobody what the last user has seen', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    await harness.server.join('Bob');
    harness.store.seen = [await harness.session.client.send(_report())];
    harness.goOffline();
    await harness.open();
    expect(harness.store.seen, hasLength(1), reason: 'Ann sees them again');
    await harness.session.logout();
    expect(harness.store.seen, isEmpty);
    harness.goOnline();
    await harness.session.login(email: 'bob@example.org', password: 'password of Bob');
    expect(harness.store.seen, isEmpty);
    await harness.settle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });
}
