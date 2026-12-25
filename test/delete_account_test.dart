import 'dart:async';

import 'package:cityfix/data/outbox.dart';
import 'package:cityfix/data/settings.dart';
import 'package:cityfix/screens/delete_account_screen.dart';
import 'package:cityfix/screens/home_screen.dart';
import 'package:cityfix/screens/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/contrast.dart';
import 'support/harness.dart';
import 'support/reports.dart';
import 'support/sizes.dart';
import 'support/unsteady_server.dart';

final deleteButton = find.byType(FilledButton);

extension on Harness {
  int count(String table) => server.db.select('SELECT count(*) AS n FROM $table').first['n'] as int;

  /// A report that is only on the phone. The network stays away.
  Future<void> letWait(String description) async {
    goOffline();
    final sent = await read<Outbox>().send(
      NewReport(
        id: Outbox.newId(),
        description: description,
        latitude: 3.139,
        longitude: 101.6869,
        createdAt: DateTime.now(),
      ),
    );
    expect(sent, isFalse);
    await settle();
  }

  Future<void> logIn(String name) async {
    await type('Email', '${name.toLowerCase()}@example.org');
    await type('Password', 'password of $name');
    await tap(find.widgetWithText(FilledButton, 'Log in'));
  }
}

void main() {
  // A tap that hits nothing would make a test pass that should not.
  setUpAll(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDownAll(() => WidgetController.hitTestWarningShouldBeFatal = false);

  group('Deleting the account', () {
    testWidgets('takes all with it, and the login says so', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      final ben = await app.server.join('Ben');
      await ben.reportProblem('From Ben');
      await app.session.client.reportProblem('From Ann');
      // As if Android had closed the app while she took a photo.
      app.read<Settings>().photoFor = 'report ${app.session.owner}';
      String kept() {
        final preferences = app.session.preferences;
        return [for (final key in preferences.getKeys()) '$key: ${preferences.get(key)}']
            .join('\n');
      }

      expect(kept(), contains('ann@example.org'));
      await app.tap('Profile');
      await app.tap('Delete account');
      expect(find.textContaining("can't be undone"), findsOneWidget);
      expect(find.textContaining('one of the staff'), findsNothing);
      expect(find.textContaining('only on this'), findsNothing);
      await app.type('Password', 'password of Ann');
      await app.tap(deleteButton);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(DeleteAccountScreen), findsNothing);
      expect(find.textContaining('Your account is deleted'), findsOneWidget);
      expect(app.count('users'), 1);
      expect(app.count('reports'), 1);
      expect(kept(), isNot(contains('ann@example.org')));
      // Nor does the app come back to it.
      await app.open();
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('needs the password', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      await app.openPage(const DeleteAccountScreen());
      await app.tap(deleteButton);
      expect(find.text('Please enter your password'), findsOneWidget);
      expect(app.server.requests['DELETE /api/me'], isNull);
      await app.type('Password', 'password of Ben');
      await app.tap(deleteButton);
      expect(find.text('This is not your password'), findsOneWidget);
      expect(app.count('users'), 1);
      await app.type('Password', 'password of Ann');
      expect(find.text('This is not your password'), findsNothing);
      await app.tap(deleteButton);
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('is not done without a network, and nothing is lost', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      await app.letWait('Broken lamp');
      await app.openPage(const DeleteAccountScreen());
      await app.type('Password', 'password of Ann');
      await app.tap(deleteButton);
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
      expect(app.session.account!.name, 'Ann');
      expect(app.read<Outbox>().waiting, hasLength(1));
      app.goOnline();
      await app.open();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(app.count('reports'), 1);
    });

    testWidgets('can not be left half way, and is asked for once', (tester) async {
      final server = UnsteadyServer();
      final app = await Harness.start(tester, name: 'Ann', server: server);
      await app.openPage(const DeleteAccountScreen());
      await app.type('Password', 'password of Ann');
      final answer = server.late['/api/me'] = Completer();
      await tester.tap(deleteButton);
      await tester.pump();
      expect(tester.widget<FilledButton>(deleteButton).onPressed, isNull);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(DeleteAccountScreen), findsOneWidget);
      answer.complete();
      await app.settle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(server.requests['DELETE /api/me'], 1);
    });

    testWidgets('takes what waits on the phone, but not what others left there', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      await app.letWait('Of Ann');
      // Somebody else has used this phone too.
      final others = app.session.owner!.replaceFirst('ann', 'ben');
      app.store.addWaiting(
        others,
        NewReport(
          id: Outbox.newId(),
          description: 'Of Ben',
          latitude: 3,
          longitude: 101,
          createdAt: DateTime.now(),
        ),
      );
      await app.openPage(const DeleteAccountScreen());
      expect(find.textContaining('One report that is only on this'), findsOneWidget);
      final owner = app.session.owner!;
      app.goOnline();
      await app.type('Password', 'password of Ann');
      expect(app.store.waiting(owner), hasLength(1));
      await app.tap(deleteButton);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(app.store.waiting(owner), isEmpty);
      expect(app.store.waiting(others), hasLength(1));

      // Whoever registers with this email now sends nothing of it.
      await app.server.join('Ann');
      await app.logIn('Ann');
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(app.read<Outbox>().waiting, isEmpty);
      expect(app.count('reports'), 0);
    });

    for (final closed in [false, true]) {
      final how = closed ? 'when the app is opened again' : 'on the next try';
      testWidgets('is found out $how if the answer got lost', (tester) async {
        final server = UnsteadyServer();
        final app = await Harness.start(tester, name: 'Ann', server: server);
        await app.letWait('Of Ann');
        app.goOnline();
        final owner = app.session.owner!;
        await app.openPage(const DeleteAccountScreen());
        await app.type('Password', 'password of Ann');
        server.lost = 'DELETE';
        await app.tap(deleteButton);
        expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
        expect(app.count('users'), 0);
        expect(app.store.waiting(owner), hasLength(1));

        // Not even now does the app learn more than that nobody is logged in.
        server.lost = '/api/accounts';
        await app.tap(deleteButton);
        expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
        expect(app.store.waiting(owner), hasLength(1));

        server.lost = null;
        closed ? await app.open() : await app.tap(deleteButton);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DeleteAccountScreen, skipOffstage: false), findsNothing);
        expect(find.textContaining('Your account is deleted'), findsOneWidget);
        expect(app.store.waiting(owner), isEmpty);
        await app.open();
        expect(find.byType(LoginScreen), findsOneWidget);

        // Whoever registers with this email now sends nothing of it.
        await server.join('Ann');
        await app.logIn('Ann');
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(app.count('reports'), 0);
      });
    }

    for (final older in [false, true]) {
      final which = older ? 'an older server' : 'the server';
      testWidgets('that never got to $which leaves what waits if the session ends', (tester) async {
        final server = UnsteadyServer();
        final app = await Harness.start(tester, name: 'Ann', server: server);
        await app.letWait('Of Ann');
        final owner = app.session.owner!;
        await app.openPage(const DeleteAccountScreen());
        await app.type('Password', 'password of Ann');
        await app.tap(deleteButton);
        expect(find.textContaining("Can't reach CityFix"), findsOneWidget);

        // Ann changes the password on another phone.
        app.goOnline();
        final other = server.client();
        await other.login(email: 'ann@example.org', password: 'password of Ann');
        await other.changePassword(current: 'password of Ann', password: 'another password');
        if (older) server.refused = '/api/accounts';
        await app.tap(deleteButton);
        expect(find.text('Please log in again'), findsOneWidget);
        expect(find.textContaining('Your account is deleted'), findsNothing);
        expect(app.store.waiting(owner), hasLength(1));

        await app.type('Email', 'ann@example.org');
        await app.type('Password', 'another password');
        await app.tap(find.widgetWithText(FilledButton, 'Log in'));
        expect(app.count('reports'), 1);
        expect(app.store.waiting(owner), isEmpty);
      });
    }

    testWidgets('tells staff what stays', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      await app.openPage(const DeleteAccountScreen());
      expect(find.textContaining('one of the staff'), findsOneWidget);
    });

    testAllSizes('fits', (tester, size, theme) async {
      final app = await Harness.start(
        tester,
        name: 'Mo',
        role: Role.moderator,
        size: size,
        theme: theme,
      );
      await app.letWait('Broken lamp');
      await app.openPage(const DeleteAccountScreen());
      expectReadable(tester);
      await app.type('Password', 'password of Mo');
      await app.tap(deleteButton);
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
    });
  });

  testWidgets('What waits stays while somebody is suspended, and goes out when they are back', (
    tester,
  ) async {
    final app = await Harness.start(tester, name: 'Ann');
    final admin = await app.server.join('Mia', role: Role.admin);
    final id = app.session.account!.id;
    await app.letWait('Broken lamp');
    app.goOnline();
    await admin.suspend(id, reason: 'Insults');
    await app.session.refresh();
    await app.settle();
    expect(find.text('Please log in again'), findsOneWidget);
    await app.logIn('Ann');
    expect(find.textContaining('Insults'), findsOneWidget);
    expect(app.count('reports'), 0);

    await admin.unsuspend(id);
    await app.tap(find.widgetWithText(FilledButton, 'Log in'));
    expect(find.byType(LoginScreen), findsNothing);
    expect(app.count('reports'), 1);
    expect(app.read<Outbox>().waiting, isEmpty);
  });
}
