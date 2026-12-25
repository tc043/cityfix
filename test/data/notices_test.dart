import 'dart:async';

import 'package:cityfix/data/notices.dart';
import 'package:cityfix/data/report_events.dart';
import 'package:cityfix/data/session.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/harness.dart';
import '../support/network.dart';
import '../support/reports.dart';

Future<String> _reportOf(CityFixClient user) async => (await user.reportProblem('Hole')).id;

void main() {
  late TestServer server;
  late Network network;
  late Session session;
  late ReportEvents events;
  late Notices notices;
  late CityFixClient bob;
  const id = '0123456789abcdef';

  /// How often the lists were told to load again.
  var changes = 0;

  int asked() => network.requests.where((request) => request == 'GET /api/notices').length;

  Future<void> login(String name) =>
      session.login(email: '${name.toLowerCase()}@example.org', password: 'password of $name');

  /// Runs with Ann logged in, who has two notices about her report.
  void noticesTest(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, (tester) async {
        server = TestServer();
        network = Network(server.httpClient);
        SharedPreferences.setMockInitialValues({'server': '${TestServer.address}'});
        final ann = await server.join('Ann');
        bob = await server.join('Bob', role: Role.moderator);
        await ann.send(
          NewReport(
            id: id,
            description: 'Pothole',
            latitude: 3,
            longitude: 101,
            createdAt: DateTime.now(),
          ),
        );
        await bob.setStatus(id, ReportStatus.inProgress);
        await bob.addComment(id, 'On our way');
        session = Session(await SharedPreferences.getInstance(), httpClient: network);
        changes = 0;
        events = ReportEvents()..addListener(() => changes++);
        notices = Notices(session, events);
        await login('Ann');
        await tester.pump();
        await body(tester);
        notices.dispose();
        events.dispose();
        session.dispose();
        await tester.pump();
        server.close();
      });

  noticesTest('asks once a minute', (tester) async {
    expect(notices.unread, 2);
    expect(notices.notices, hasLength(2));
    expect(asked(), 1);
    await tester.pump(const Duration(seconds: 59));
    expect(asked(), 1);
    await tester.pump(const Duration(seconds: 1));
    expect(asked(), 2);
    server.offline = true;
    await tester.pump(Notices.interval);
    expect(notices.unread, 2, reason: 'What is known stays');
    server.offline = false;
    await tester.pump(Notices.interval);
    expect(asked(), 4);
  });

  noticesTest('does not ask in the background, and at once when it comes back', (tester) async {
    void go(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);

    // Something small above the app is no reason to stop, nor to ask again.
    go([AppLifecycleState.inactive, AppLifecycleState.resumed]);
    expect(asked(), 1);
    go([AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
    await tester.pump(Notices.interval * 10);
    expect(asked(), 1);
    go([AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await tester.pump();
    expect(asked(), 2);
    await tester.pump(Notices.interval);
    expect(asked(), 3);

    // Whoever logs out in between is not asked for.
    go([AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
    await session.logout();
    go([AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await tester.pump(Notices.interval);
    expect(asked(), 3);
  });

  noticesTest('shows nobody what was for the last user', (tester) async {
    final answer = Completer<void>();
    network.before = (request) async {
      if (request.url.path != '/api/notices') return null;
      final anns = await server.httpClient.get(request.url, headers: request.headers);
      await answer.future;
      return anns;
    };
    final late = notices.refresh();
    await tester.pump();
    await session.logout();
    expect(notices.notices, isNull);
    expect(notices.unread, 0);
    network.before = null;
    await login('Bob');
    await tester.pump();
    expect(notices.notices, isEmpty, reason: 'It did not wait for the answer for Ann');
    answer.complete();
    await late;
    expect(notices.notices, isEmpty);
    expect(notices.unread, 0);
    await session.logout();
    final before = asked();
    await tester.pump(Notices.interval * 3);
    expect(asked(), before, reason: 'Nobody is logged in');
  });

  noticesTest('tells the lists about news, but not at the start', (tester) async {
    await tester.pump(Notices.interval);
    expect(changes, 0);
    await bob.setStatus(id, ReportStatus.resolved);
    await tester.pump(Notices.interval);
    expect(notices.unread, 3);
    expect(changes, 1);
    await notices.markRead();
    await tester.pump(Notices.interval * 3);
    expect(changes, 1);
    // Another user starts from the beginning.
    await session.logout();
    await login('Bob');
    await tester.pump();
    await session.logout();
    await login('Ann');
    await tester.pump(Notices.interval);
    expect(changes, 1);
  });

  noticesTest('tells the lists once when the network is back', (tester) async {
    server.offline = true;
    await tester.pump(Notices.interval * 2);
    expect(changes, 0);
    server.offline = false;
    await tester.pump(Notices.interval);
    expect(changes, 1);
    await tester.pump(Notices.interval);
    expect(changes, 1);
  });

  noticesTest('knows at once when what was reported to the staff is gone', (tester) async {
    events.changed();
    await tester.pump();
    expect(asked(), 1, reason: 'It is nothing to Ann');
    final cleo = await server.join('Cleo');
    await cleo.flag(id, reason: FlagReason.spam);
    await session.logout();
    await login('Bob');
    await tester.pump();
    expect(notices.flagged, 1);
    await bob.removeReport(id, reason: 'Spam');
    events.changed();
    await tester.pump();
    expect(notices.flagged, 0);
    final before = asked();
    events.changed();
    await tester.pump();
    expect(asked(), before, reason: 'There is nothing that could go');
    await cleo.flag(await _reportOf(bob), reason: FlagReason.spam);
    await tester.pump(Notices.interval);
    expect(notices.flagged, 1);
    await session.logout();
    expect(notices.flagged, 0);
  });

  noticesTest('takes a failure for one user as nothing about the next', (tester) async {
    network.before = (_) => throw const OfflineException();
    await tester.pump(Notices.interval);
    await session.logout();
    network.before = null;
    await login('Bob');
    await tester.pump(Notices.interval);
    expect(notices.notices, isEmpty);
    expect(changes, 0);
  });

  noticesTest('never asks twice at once', (tester) async {
    final answer = Completer<void>();
    network.before = (_) async {
      await answer.future;
      return null;
    };
    final before = asked();
    final asking = [notices.refresh(), notices.refresh()];
    await tester.pump(const Duration(seconds: 1));
    expect(asked(), before + 1);
    answer.complete();
    await Future.wait(asking);
    await notices.refresh();
    expect(asked(), before + 2);
  });

  noticesTest('tells who asks that there is no network', (tester) async {
    server.offline = true;
    await expectLater(notices.refresh(), throwsA(isA<OfflineException>()));
    server.offline = false;
    await notices.refresh();
  });

  noticesTest('shows at once that all are read', (tester) async {
    var told = 0;
    notices.addListener(() => told++);
    final answer = Completer<void>();
    network.before = (request) async {
      if (request.method == 'POST') await answer.future;
      return null;
    };
    final marking = notices.markRead();
    expect(notices.unread, 0);
    expect(notices.notices!.every((notice) => notice.read), isTrue);
    expect(notices.notices!.first.commentBy, 'Bob');
    expect(told, 1);
    // The server does not know yet, and says that they are unread.
    await notices.refresh();
    expect(notices.unread, 0);
    answer.complete();
    await marking;
    await notices.refresh();
    expect(notices.unread, 0);
    expect(notices.notices, hasLength(2));

    network.requests.clear();
    await notices.markRead();
    expect(network.requests, isEmpty, reason: 'There is nothing to mark');
  });

  noticesTest('drops an answer from before they were read', (tester) async {
    final answer = Completer<void>();
    network.before = (request) async {
      if (request.method != 'GET') return null;
      final old = await server.httpClient.get(request.url, headers: request.headers);
      await answer.future;
      return old;
    };
    final late = notices.refresh();
    await tester.pump();
    await notices.markRead();
    answer.complete();
    await late;
    expect(notices.unread, 0);
  });

  noticesTest('brings them back if the server could not be told', (tester) async {
    server.offline = true;
    await expectLater(notices.markRead(), throwsA(isA<OfflineException>()));
    server.offline = false;
    await tester.pump(Notices.interval);
    expect(notices.unread, 2);
  });
}
