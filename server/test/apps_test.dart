import 'dart:convert';

import 'package:test/test.dart';

import 'support.dart';

/// What the server says to apps of any age, in their language.
void main() {
  const kualaLumpur = Area(south: 2.9, west: 101.5, north: 3.3, east: 101.9);

  test('every answer of the API says which version it is from, also an error', () async {
    final server = TestServer();
    addTearDown(server.close);
    final ann = await server.join('Ann');
    for (final (method, path, token, status) in [
      ('GET', '/api/health', null, 200),
      ('GET', '/api/me', ann.token, 200),
      ('GET', '/api/me', null, 401),
      ('GET', '/api/nothing', null, 404),
      ('GET', '/api', null, 404),
      ('POST', '/api/login', null, 400),
      ('GET', '/api/reports?status=gone', ann.token, 400),
    ]) {
      final answer = await server.ask(method, path, token: token);
      expect((answer.statusCode, answer.headers[apiHeader]), (status, '$apiVersion'), reason: path);
    }
    server.db.execute('ALTER TABLE reports RENAME TO lost');
    await logOf(() async {
      final broken = await server.ask('GET', '/api/reports', token: ann.token);
      expect((broken.statusCode, broken.headers[apiHeader]), (500, '$apiVersion'));
    });
  });

  test('an app that is too old is told to update', () async {
    final server = TestServer(oldest: apiVersion);
    addTearDown(server.close);
    // The app of this version still gets through.
    final ann = await server.join('Ann');
    await ann.me();
    for (final header in [
      <String, String>{},
      {apiHeader: '${apiVersion - 1}'},
      {apiHeader: 'new'},
    ]) {
      for (final (method, path) in [
        ('GET', '/api/me'),
        ('POST', '/api/login'),
        ('GET', '/api/about'),
        ('PUT', '/api/me/avatar'),
      ]) {
        final answer = await server.ask(
          method,
          path,
          token: ann.token,
          headers: {...header, 'accept-language': 'ms'},
          body: method == 'GET' ? null : '{}',
        );
        expect(answer.statusCode, 426, reason: '$path $header');
        expect(jsonDecode(answer.body), {'error': contains('Sila kemas kini aplikasi')});
      }
      // That is not from an app.
      expect((await server.ask('GET', '/api/health', headers: header)).statusCode, 200);
      expect((await server.ask('GET', '/photos/x', headers: header)).statusCode, 404);
    }
    // For now, apps from before there was a number are fine.
    final now = TestServer();
    addTearDown(now.close);
    expect((await now.ask('GET', '/api/about')).statusCode, 200);
  });

  test('an app from before there was a number can still read its notices', () async {
    final server = TestServer();
    addTearDown(server.close);
    final ann = await server.join('Ann');
    final mod = await server.join('Mod', role: Role.moderator);
    await ann.send(pothole('1'));
    await ann.send(pothole('2'));
    await mod.setStatus(reportId('1'), ReportStatus.rejected, note: 'No');
    await mod.addComment(reportId('1'), 'Sorry');
    await mod.removeReport(reportId('2'), reason: 'No');
    final answer = await server.ask('GET', '/api/notices', token: ann.token);
    final json = jsonDecode(answer.body) as Json;
    final notices = (json['notices']! as List<Object?>).cast<Json>();
    expect(json['unread'], 2);
    expect(notices.map((n) => (n['reportId'], n['description'], n['status'], n['commentBy'])), [
      (reportId('1'), 'Pothole 1', null, 'Mod'),
      (reportId('1'), 'Pothole 1', 'rejected', null),
    ]);
    expect((await ann.notices()).unread, 3);
  });

  test('people are answered in their language, and in English if there is no other', () async {
    final server = TestServer();
    addTearDown(server.close);
    final ann = await server.join('Ann');
    for (final (language, words) in [
      ('ms', 'Sila masukkan nama anda'),
      ('ms-MY,ms;q=0.9,en;q=0.8', 'Sila masukkan nama anda'),
      ('en', 'Please enter your name'),
      ('zh', 'Please enter your name'),
    ]) {
      ann.language = language;
      await expectLater(ann.rename(' '), refused(400, field: 'name', message: words));
    }
    final answer = await server.ask(
      'GET',
      '/api/me',
      headers: {'accept-language': 'ms', 'authorization': 'Bearer x'},
    );
    expect(jsonDecode(answer.body), {'error': 'Sila log masuk semula'});
  });

  group('about', () {
    test('says how to reach whoever runs the server, and where reports can be', () async {
      final server = TestServer(contact: 'help@example.org', area: kualaLumpur);
      addTearDown(server.close);
      final about = await server.client().about();
      expect(about.contact, 'help@example.org');
      expect(about.area!.toJson(), kualaLumpur.toJson());
    });

    test('can have nothing to say', () async {
      final server = TestServer();
      addTearDown(server.close);
      final answer = await server.ask('GET', '/api/about');
      expect(jsonDecode(answer.body), {'contact': null, 'area': null});
    });
  });

  test('a report has to be in the area, if there is one', () async {
    final server = TestServer(area: kualaLumpur);
    addTearDown(server.close);
    final ann = await server.join('Ann');
    await ann.send(pothole('1'));
    NewReport at(double latitude, double longitude) => NewReport(
      id: reportId('2'),
      description: 'Pothole',
      latitude: latitude,
      longitude: longitude,
      createdAt: DateTime.now(),
      photo: jpeg,
    );
    // Antarctica, Penang, and just over the border.
    for (final (latitude, longitude) in [(-80.0, 0.0), (5.4, 100.3), (3.301, 101.6)]) {
      await expectLater(
        ann.send(at(latitude, longitude)),
        refused(400, field: 'place', message: contains('outside the area')),
      );
    }
    expect((server.count('reports'), server.count('photos')), (1, 0));
    await ann.send(at(3.3, 101.5));
    final everywhere = TestServer();
    addTearDown(everywhere.close);
    await (await everywhere.join('Ann')).send(at(-80, 0));
  });

  test('whoever runs it is told once if there is a proxy that it does not know of', () async {
    Future<String> log({required bool behindProxy, required bool passedOn}) async {
      final server = TestServer(behindProxy: behindProxy);
      final log = await logOf(() async {
        for (var i = 0; i < 3; i++) {
          final headers = {if (passedOn) 'x-forwarded-for': '10.0.0.$i'};
          await server.ask('GET', '/api/health', headers: headers);
        }
      });
      server.close();
      return log;
    }

    final said = await log(behindProxy: false, passedOn: true);
    expect('--behind-proxy'.allMatches(said), hasLength(1));
    expect(await log(behindProxy: true, passedOn: true), isEmpty);
    expect(await log(behindProxy: false, passedOn: false), isEmpty);
  });
}
