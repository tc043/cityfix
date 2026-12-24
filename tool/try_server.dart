// A part of tool/check.dart: uses a server that is running, over the network and with the client of
// the app.
//
//     dart tool/try_server.dart http://localhost:8080 before
//     dart tool/try_server.dart http://localhost:8080 after
//
// "before" fills a new server. "after" looks for all of it once mod@example.org is a moderator and
// the server has started again.
import 'dart:io';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:http/http.dart' as http;

const _password = 'only for this check';
const _jpeg = [0xFF, 0xD8, 0xFF, 0xC0, 0, 11, 8, 0, 1, 0, 1, 1, 1, 17, 0];
const _id = 'report-of-the-check';

Future<void> main(List<String> arguments) async {
  final [address, step] = arguments;
  final server = Uri.parse(address);
  await (step == 'before' ? _before(server) : _after(server));
  // Connections that are still open would keep the program waiting.
  await stdout.flush();
  exit(exitCode);
}

Future<void> _before(Uri server) async {
  final ann = CityFixClient(server);
  await ann.register(name: 'Ann', email: 'ann@example.org', password: _password);
  await CityFixClient(server).register(name: 'Mod', email: 'mod@example.org', password: _password);
  final sent = await ann.send(
    NewReport(
      id: _id,
      description: 'Pothole',
      latitude: 3.139,
      longitude: 101.6869,
      createdAt: DateTime.now(),
      photo: _jpeg,
    ),
  );
  final photo = await http.get(ann.photoUrl(sent.photo!));
  _expect('the photo', photo.bodyBytes.join(' '), _jpeg.join(' '));
  _expect('the type of the photo', photo.headers['content-type'], 'image/jpeg');
}

Future<void> _after(Uri server) async {
  final mod = CityFixClient(server);
  await mod.login(email: 'mod@example.org', password: _password);
  await mod.setStatus(_id, ReportStatus.resolved);
  await mod.addComment(_id, 'Filled');

  final ann = CityFixClient(server);
  await ann.login(email: 'ann@example.org', password: _password);
  final report = (await ann.reports()).items.single;
  _expect('the report', report.description, 'Pothole');
  _expect('its status', report.status, ReportStatus.resolved);
  _expect('its photo', (await http.get(ann.photoUrl(report.photo!))).statusCode, 200);
  _expect('the notices', (await ann.notices()).unread, 2);
  await ann.logout();
  stdout.writeln('2 users, a report with a photo, a status, a comment and 2 notices');
}

void _expect(String what, Object? found, Object? expected) {
  if (found == expected) return;
  stdout.writeln('$what: $found, but it should be $expected');
  exitCode = 1;
}
