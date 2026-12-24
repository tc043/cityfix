import 'dart:async';

import 'package:cityfix/data/local_store.dart';
import 'package:cityfix/data/no_store.dart';
import 'package:cityfix/data/outbox.dart';
import 'package:cityfix/data/report_events.dart';
import 'package:cityfix/data/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../support/harness.dart';
import '../support/network.dart';

/// A phone with an outbox, and what is around it.
class Phone {
  final server = TestServer();
  late final network = Network(server.httpClient);
  LocalStore store = LocalStore.inMemory();
  late Session session;
  late ReportEvents events;
  late Outbox outbox;

  /// How often the lists were told to load again.
  int changes = 0;

  /// Starts the app, again if it runs.
  Future<void> open() async {
    session = Session(await SharedPreferences.getInstance(), httpClient: network);
    events = ReportEvents()..addListener(() => changes++);
    outbox = Outbox(session, store, events);
  }

  void close() {
    outbox.dispose();
    events.dispose();
    session.dispose();
  }

  Future<void> login(String name) =>
      session.login(email: '${name.toLowerCase()}@example.org', password: 'password of $name');

  /// The descriptions of the reports that arrived.
  List<Object?> get arrived => [
    for (final row in server.db.select('SELECT description FROM reports ORDER BY rowid'))
      row['description'],
  ];

  List<String> get waiting => [for (final report in outbox.waiting) report.description];

  int get sent => network.requests.where((request) => request.startsWith('PUT')).length;
}

NewReport report(String description, {List<int>? photo}) => NewReport(
  id: Outbox.newId(),
  description: description,
  latitude: 3.139,
  longitude: 101.6869,
  address: 'Jalan Ampang',
  createdAt: DateTime.now().subtract(const Duration(hours: 1)),
  photo: photo,
);

void main() {
  /// Runs with Ann logged in. Bob has an account too.
  void outboxTest(String name, Future<void> Function(WidgetTester tester, Phone phone) body) =>
      testWidgets(name, (tester) async {
        final phone = Phone();
        SharedPreferences.setMockInitialValues({'server': '${TestServer.address}'});
        await phone.server.join('Ann');
        await phone.server.join('Bob');
        await phone.open();
        await phone.login('Ann');
        await body(tester, phone);
        phone.close();
        await tester.pump();
        phone.store.close();
        phone.server.close();
      });

  outboxTest('sends a report at once', (tester, phone) async {
    expect(await phone.outbox.send(report('Pothole', photo: onePixel)), isTrue);
    expect(phone.arrived, ['Pothole']);
    expect(phone.waiting, isEmpty);
    expect(phone.store.waiting(phone.session.owner!), isEmpty);
    expect(phone.changes, 1);
  });

  outboxTest('tries every minute while something waits', (tester, phone) async {
    phone.server.offline = true;
    final pothole = report('Pothole', photo: onePixel);
    expect(await phone.outbox.send(pothole), isFalse);
    expect(await phone.outbox.send(report('Lamp')), isFalse);
    expect(phone.waiting, ['Pothole', 'Lamp']);
    expect(phone.changes, 0);

    await tester.pump(Outbox.interval);
    expect(phone.waiting, ['Pothole', 'Lamp']);
    phone.server.offline = false;
    await tester.pump(Outbox.interval);
    expect(phone.waiting, isEmpty);
    expect(phone.arrived, ['Pothole', 'Lamp']);
    expect(phone.changes, 1);

    final arrived = await phone.session.client.report(pothole.id);
    expect(arrived.photo, isNotNull);
    expect(arrived.address, 'Jalan Ampang');
    expect(arrived.createdAt.difference(pothole.createdAt).inSeconds.abs(), lessThan(5));

    final requests = phone.network.requests.length;
    await tester.pump(Outbox.interval * 5);
    expect(phone.network.requests, hasLength(requests), reason: 'Nothing waits any more');
  });

  outboxTest('sends what waited when the app starts', (tester, phone) async {
    phone.server.offline = true;
    await phone.outbox.send(report('Pothole', photo: onePixel));
    phone.close();
    phone.server.offline = false;
    await phone.open();
    expect(phone.waiting, ['Pothole']);
    expect(phone.outbox.waiting.single.photo, onePixel);
    await tester.pump();
    expect(phone.arrived, ['Pothole']);
    expect(phone.waiting, isEmpty);
  });

  for (final status in [401, 404, 426, 429, 500, 503]) {
    outboxTest('keeps a report for later after an answer of $status', (tester, phone) async {
      phone.network.before = (_) async => refusal(status, 'Not now');
      expect(await phone.outbox.send(report('Pothole')), isFalse);
      phone.network.before = null;
      if (status == 401) {
        expect(phone.session.account, isNull);
        expect(phone.waiting, isEmpty);
        await phone.login('Ann');
      }
      expect(phone.waiting, ['Pothole']);
      expect(phone.outbox.refused, isEmpty);
      await tester.pump(Outbox.interval);
      expect(phone.arrived, ['Pothole']);
      expect(phone.waiting, isEmpty);
    });
  }

  for (final (status, reason) in [(400, 'No'), (409, 'Taken'), (413, 'Too large')]) {
    outboxTest('does not keep a new report that is refused with $status', (tester, phone) async {
      phone.network.before = (_) async => refusal(status, reason);
      await expectLater(
        phone.outbox.send(report('Pothole')),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', reason)),
      );
      expect(phone.waiting, isEmpty);
      expect(phone.store.waiting(phone.session.owner!), isEmpty);
    });

    outboxTest('says why one that waited is refused with $status, and sends the next', (
      tester,
      phone,
    ) async {
      phone.server.offline = true;
      final bad = report('Bad');
      await phone.outbox.send(bad);
      await phone.outbox.send(report('Good'));
      phone.server.offline = false;
      phone.network.before = (request) async =>
          request.url.path.endsWith(bad.id) ? refusal(status, reason) : null;
      await tester.pump(Outbox.interval);
      expect(phone.arrived, ['Good']);
      expect(phone.waiting, ['Bad']);
      expect(phone.outbox.refused, {bad.id: reason});

      // It is not sent again, not even by another start, but the user still sees it.
      final sent = phone.sent;
      await tester.pump(Outbox.interval * 3);
      phone.close();
      await phone.open();
      await tester.pump(Outbox.interval);
      expect(phone.sent, sent);
      expect(phone.outbox.refused, {bad.id: reason});

      await phone.outbox.remove(bad.id);
      expect(phone.waiting, isEmpty);
      expect(phone.outbox.refused, isEmpty);
      phone.close();
      await phone.open();
      expect(phone.waiting, isEmpty);
    });
  }

  outboxTest('waits until the app was updated', (tester, phone) async {
    phone.network.before = (_) async => refusal(426, 'Too old');
    expect(await phone.outbox.send(report('Pothole')), isFalse);
    phone.network.before = (_) async => unreadable;
    expect(await phone.outbox.send(report('Lamp')), isFalse);
    await tester.pump(Outbox.interval);
    expect(phone.waiting, ['Pothole', 'Lamp']);
    expect(phone.outbox.refused, isEmpty);

    phone.close();
    phone.network.before = null;
    await phone.open();
    await tester.pump();
    expect(phone.arrived, ['Pothole', 'Lamp']);
    expect(phone.waiting, isEmpty);
  });

  outboxTest('is not held up by one that the server fails with', (tester, phone) async {
    phone.server.offline = true;
    final bad = report('Bad');
    await phone.outbox.send(bad);
    await phone.outbox.send(report('Good'));
    phone.server.offline = false;
    phone.network.before = (request) async =>
        request.url.path.endsWith(bad.id) ? refusal(500, 'Oops') : null;
    await tester.pump(Outbox.interval);
    expect(phone.arrived, ['Good']);
    expect(phone.waiting, ['Bad']);
    expect(phone.outbox.refused, isEmpty);
  });

  outboxTest('sends nothing twice at the same time', (tester, phone) async {
    final answer = Completer<void>();
    phone.network.before = (request) async {
      if (request.method == 'PUT') await answer.future;
      return null;
    };
    final pothole = report('Pothole');
    final sending = [phone.outbox.send(pothole), phone.outbox.send(pothole)];
    await tester.pump();
    expect(phone.sent, 1);
    answer.complete();
    expect(await Future.wait(sending), [true, true]);

    phone.server.offline = true;
    await phone.outbox.send(report('Lamp'));
    phone.server.offline = false;
    phone.network.requests.clear();
    final again = Completer<void>();
    phone.network.before = (_) async {
      await again.future;
      return null;
    };
    final rounds = [phone.outbox.sendWaiting(), phone.outbox.sendWaiting()];
    await tester.pump(const Duration(seconds: 5));
    rounds.add(phone.outbox.sendWaiting());
    await tester.pump(const Duration(seconds: 5));
    expect(phone.sent, 1);
    again.complete();
    await Future.wait(rounds);
    expect(phone.sent, 1);
    expect(phone.arrived, ['Pothole', 'Lamp']);
  });

  outboxTest('keeps a report if the app is closed before the answer', (tester, phone) async {
    phone.network.before = (_) => Completer<Never>().future;
    unawaited(phone.outbox.send(report('Pothole')));
    await tester.pump();
    phone.close();
    phone.network.before = null;
    await phone.open();
    expect(phone.waiting, ['Pothole']);
    await tester.pump();
    expect(phone.arrived, ['Pothole']);
    // The first request gives up, and nobody is there any more to try again.
    await tester.pump(const Duration(minutes: 2));
    expect(phone.sent, 2);
  });

  outboxTest('keeps the reports of a user from the next one', (tester, phone) async {
    phone.server.offline = true;
    await phone.outbox.send(report('From Ann'));
    await phone.session.logout();
    expect(phone.waiting, isEmpty);
    phone.server.offline = false;
    await phone.login('Bob');
    expect(phone.waiting, isEmpty);
    await tester.pump(Outbox.interval * 2);
    expect(phone.arrived, isEmpty);

    await phone.session.logout();
    await phone.login('Ann');
    await tester.pump();
    expect(phone.arrived, ['From Ann']);
    expect((await phone.session.client.reports(mine: true)).items, hasLength(1));
  });

  outboxTest('sends nothing in the name of the next user', (tester, phone) async {
    phone.server.offline = true;
    await phone.outbox.send(report('One'));
    await phone.outbox.send(report('Two'));
    phone.server.offline = false;
    final answer = Completer<void>();
    phone.network.before = (request) async {
      if (request.method == 'PUT') await answer.future;
      return null;
    };
    final round = phone.outbox.sendWaiting();
    await tester.pump();
    await phone.session.logout();
    await phone.login('Bob');
    answer.complete();
    await round;
    await tester.pump(Outbox.interval);
    expect((await phone.session.client.reports(mine: true)).items, isEmpty);

    await phone.session.logout();
    await phone.login('Ann');
    await tester.pump(Outbox.interval);
    expect((await phone.session.client.reports(mine: true)).items, hasLength(2));
    expect(phone.waiting, isEmpty);
  });

  outboxTest('sends nothing to another server', (tester, phone) async {
    phone.server.offline = true;
    await phone.outbox.send(report('Pothole'));
    phone.server.offline = false;
    // Even if it is a copy, where Ann has an account too.
    await phone.session.changeServer(Uri.parse('https://copy.test'));
    await phone.login('Ann');
    expect(phone.waiting, isEmpty);
    await tester.pump(Outbox.interval * 2);
    expect(phone.arrived, isEmpty);

    await phone.session.changeServer(TestServer.address);
    await phone.login('Ann');
    await tester.pump();
    expect(phone.arrived, ['Pothole']);
  });

  outboxTest('does not send what the user removed meanwhile', (tester, phone) async {
    phone.server.offline = true;
    await phone.outbox.send(report('One'));
    final two = report('Two');
    await phone.outbox.send(two);
    phone.server.offline = false;
    final answer = Completer<void>();
    phone.network.before = (_) async {
      await answer.future;
      return null;
    };
    final round = phone.outbox.sendWaiting();
    await phone.outbox.remove(two.id);
    answer.complete();
    await round;
    expect(phone.arrived, ['One']);
  });

  outboxTest('sends what waited to a server that was set up again', (tester, phone) async {
    phone.server.offline = true;
    await phone.outbox.send(report('Pothole'));
    phone.server.offline = false;
    phone.server.db.execute('DELETE FROM users');
    await phone.session.refresh();
    expect(phone.waiting, isEmpty);
    await phone.session.register(name: 'Ann', email: 'Ann@example.org', password: 'new password');
    await tester.pump();
    expect(phone.arrived, ['Pothole']);
  });

  group('A report that is removed while it is sent', () {
    late Completer<void> answer;
    late NewReport pothole;

    /// What comes in place of the server's answer, if anything.
    http.Response Function()? instead;

    /// Lets one wait, and then sends it until [answer] is there.
    Future<void> startSending(Phone phone) async {
      answer = Completer();
      pothole = report('Pothole');
      instead = null;
      phone.server.offline = true;
      await phone.outbox.send(pothole);
      phone.server.offline = false;
      phone.network.before = (request) async {
        await answer.future;
        if (instead == null || request.method != 'PUT') return null;
        await phone.server.httpClient.send(request);
        return instead!();
      };
      unawaited(phone.outbox.sendWaiting());
      expect(phone.outbox.isBeingSent(pothole.id), isTrue);
    }

    for (final (moment, other) in <(String, http.Response Function()?)>[
      ('after an answer', null),
      ('also without an answer', () => throw http.ClientException('Lost')),
      ('also after an answer that this version can not read', () => unreadable),
    ]) {
      outboxTest('is removed on the server, $moment', (tester, phone) async {
        await startSending(phone);
        instead = other;
        final removed = phone.outbox.remove(pothole.id);
        expect(phone.waiting, isEmpty);
        answer.complete();
        await removed;
        expect(phone.outbox.isBeingSent(pothole.id), isFalse);
        expect(phone.arrived, isEmpty);
        expect(phone.network.requests.last, 'DELETE /api/reports/${pothole.id}');
        expect(phone.changes, 1, reason: 'The lists never show it');
        await tester.pump(Outbox.interval * 2);
        expect(phone.arrived, isEmpty);
      });
    }

    outboxTest('is also removed if it arrived before the user had decided', (tester, phone) async {
      await startSending(phone);
      answer.complete();
      await tester.pump();
      expect(phone.arrived, ['Pothole']);
      await phone.outbox.remove(pothole.id);
      expect(phone.arrived, isEmpty);
    });

    outboxTest('says so if it can not be removed any more', (tester, phone) async {
      await startSending(phone);
      final removed = expectLater(
        phone.outbox.remove(pothole.id),
        throwsA(isA<OfflineException>()),
      );
      phone.network.before = (_) => throw http.ClientException('No network');
      answer.complete();
      await removed;
      expect(phone.arrived, ['Pothole']);
      expect(phone.waiting, isEmpty);
      expect(phone.changes, greaterThan(0));
    });
  });

  outboxTest('gives the same report every time', (tester, phone) async {
    // A picture of its photo would be read again, and flicker.
    phone.server.offline = true;
    await phone.outbox.send(report('Pothole', photo: onePixel));
    expect(phone.outbox.waiting.single, same(phone.outbox.waiting.single));
  });

  outboxTest('fails where nothing can be kept', (tester, phone) async {
    phone.close();
    phone.store = NoStore();
    await phone.open();
    phone.server.offline = true;
    await expectLater(phone.outbox.send(report('Pothole')), throwsA(isA<OfflineException>()));
    expect(phone.waiting, isEmpty);
    phone.server.offline = false;
    phone.network.before = (_) async => refusal(500, 'Oops');
    await expectLater(phone.outbox.send(report('Pothole')), throwsA(isA<ApiException>()));
    phone.network.before = null;
    expect(await phone.outbox.send(report('Pothole')), isTrue);
  });

  outboxTest('does not pretend to keep a report on a full phone', (tester, phone) async {
    phone.close();
    phone.store = FullStore();
    await phone.open();
    phone.server.offline = true;
    await expectLater(phone.outbox.send(report('Pothole')), throwsA(isA<OfflineException>()));
    expect(phone.waiting, isEmpty);
    phone.server.offline = false;
    expect(await phone.outbox.send(report('Pothole')), isTrue);
  });

  outboxTest('goes on if the phone gets full while reports wait', (tester, phone) async {
    phone.close();
    final store = phone.store = StoreThatGetsFull();
    await phone.open();
    phone.server.offline = true;
    final bad = report('Bad');
    await phone.outbox.send(bad);
    await phone.outbox.send(report('Pothole'));
    store.full = true;
    phone.server.offline = false;
    phone.network.before = (request) async =>
        request.url.path.endsWith(bad.id) ? refusal(400, 'Not in this city') : null;
    await phone.outbox.sendWaiting();
    expect(phone.outbox.refused, {bad.id: 'Not in this city'});
    expect(phone.arrived, ['Pothole']);
    expect(phone.waiting, ['Bad']);
    await phone.outbox.remove(bad.id);
    expect(phone.waiting, isEmpty);
  });
}

class StoreThatGetsFull extends FullStore {
  bool full = false;

  void _write() => full ? throw StateError('Full') : null;

  @override
  void addWaiting(String owner, NewReport report) => _write();
  @override
  void removeWaiting(String id) => _write();
  @override
  void setRefused(String id, String reason) => _write();
}

class FullStore extends NoStore {
  @override
  bool get keeps => true;
}
