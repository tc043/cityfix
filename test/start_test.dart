import 'dart:async';
import 'dart:convert';

import 'package:cityfix/app.dart';
import 'package:cityfix/data/local_store.dart';
import 'package:cityfix/data/outbox.dart';
import 'package:cityfix/data/session.dart';
import 'package:cityfix/screens/home_screen.dart';
import 'package:cityfix/screens/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';
import 'support/network.dart';

/// A page that only makes sense while somebody is logged in, with everything that can be open.
class _Page extends StatelessWidget {
  const _Page();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        Text('Page of ${context.watch<Session>().account!.name}'),
        TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (context) =>
                AlertDialog(title: Text('Dialog of ${context.watch<Session>().account!.name}')),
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

    testWidgets('by the server, nothing stays open and the user is told', (tester) async {
      final harness = await startWithOpenPages(tester);
      harness.server.db.execute('DELETE FROM sessions');
      await harness.session.refresh();
      await tester.pump();
      expectOnlyLogin();
      await harness.settle();
      // Any page with a Scaffold shows the message.
      final navigator = Navigator.of(tester.element(find.byType(LoginScreen)));
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold())));
      await harness.settle();
      expect(find.text('Message'), findsNothing);
      expect(find.text('Please log in again'), findsWidgets);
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
