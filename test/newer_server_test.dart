import 'dart:convert';

import 'package:cityfix/screens/blocked_screen.dart';
import 'package:cityfix/screens/delete_account_screen.dart';
import 'package:cityfix/screens/notices_screen.dart';
import 'package:cityfix/screens/report_screen.dart';
import 'package:cityfix/screens/rules_screen.dart';
import 'package:cityfix/widgets/status_chip.dart';
import 'package:cityfix/widgets/status_mark.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';
import 'support/reports.dart';
import 'support/rows.dart';

/// A server that says "assigned" for a status and "merged" for a notice, which this version does not
/// know.
class _NewerServer extends TestServer {
  late final http.Client _client = _NewerClient(super.httpClient);

  @override
  http.Client get httpClient => _client;
}

class _NewerClient extends http.BaseClient {
  _NewerClient(this._inner);

  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    // Whoever asks for those in progress does not get the assigned ones.
    if (request.url.queryParameters case {'status': final String asked}) {
      final others = asked.split(',').where((status) => status != 'in_progress').join(',');
      final url = request.url.replace(
        queryParameters: {...request.url.queryParameters, 'status': others},
      );
      request = http.Request(request.method, url)..headers.addAll(request.headers);
    }
    final answer = await http.Response.fromStream(await _inner.send(request));
    final body = utf8
        .decode(answer.bodyBytes)
        .replaceAll('"in_progress"', '"assigned"')
        .replaceAll('"reportRemoved"', '"merged"');
    return http.StreamedResponse(Stream.value(utf8.encode(body)), answer.statusCode);
  }
}

/// The first version of the server: it knows no blocks, flags or people, and says no version.
class _OlderServer extends TestServer {
  late final http.Client _client = _OlderClient(super.httpClient);

  @override
  http.Client get httpClient => _client;
}

class _OlderClient extends http.BaseClient {
  _OlderClient(this._inner);

  static final _new = RegExp('^/api/(about|blocks|flags|people)');
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (_new.hasMatch(request.url.path) ||
        request.method == 'DELETE' && request.url.path == '/api/me') {
      return http.StreamedResponse(
        Stream.value(utf8.encode('{"error": "There is nothing here"}')),
        404,
      );
    }
    final answer = await _inner.send(request);
    if (request.url.path != '/api/notices') {
      return http.StreamedResponse(answer.stream, answer.statusCode);
    }
    // It called the text of a notice something else.
    final notices = await answer.stream.bytesToString();
    final asBefore = utf8.encode(notices.replaceAll('"text":', '"description":'));
    return http.StreamedResponse(Stream.value(asBefore), answer.statusCode);
  }
}

Finder _numbers(String status) => find.descendant(
  of: find.ancestor(of: find.text(status), matching: find.byType(Row)).first,
  matching: find.byType(Text),
);

void main() {
  testWidgets('a status that this version does not know is one of the others', (tester) async {
    final server = _NewerServer();
    await server.join('Ben');
    addReport(server, latitude: 3.145);
    final id = addReport(server, status: ReportStatus.inProgress, description: 'Broken lamp');
    addReport(server, latitude: 3.13, status: ReportStatus.inProgress);
    addReport(server, latitude: 3.12, status: ReportStatus.resolved);
    final app = await Harness.start(tester, name: 'Mo', role: Role.moderator, server: server);
    void isFine() {
      expect(find.textContaining("Can't reach"), findsNothing);
      expect(find.textContaining('went wrong'), findsNothing);
    }

    // It is in the numbers, and they still add up.
    final shares = <String, List<String>>{
      for (final status in ['Pending', 'In progress', 'Resolved', 'Rejected', 'Other'])
        status: [for (final text in tester.widgetList<Text>(_numbers(status))) text.data!],
    };
    expect(shares, {
      'Pending': ['Pending', '1', '25%'],
      'In progress': ['In progress', '0', '0%'],
      'Resolved': ['Resolved', '1', '25%'],
      'Rejected': ['Rejected', '0', '0%'],
      'Other': ['Other', '2', '50%'],
    });
    isFine();

    // It is on the map once nothing is left out, and the legend says what the sign means.
    await tester.tap(find.byIcon(Icons.map));
    await app.settle();
    await tester.pump(const Duration(milliseconds: 400));
    await app.settle();
    expect(find.bySemanticsLabel('Report, Pending'), findsOneWidget);
    expect(find.text('Other'), findsNothing);
    await app.tap('Resolved');
    expect(find.bySemanticsLabel('Report, Other'), findsNWidgets(2));
    expect(find.text('Other'), findsOneWidget);
    isFine();

    // It is in the list, but not a choice.
    await app.tap('Reports');
    expect(find.widgetWithText(StatusChip, 'Other'), findsNWidgets(2));
    expect(find.widgetWithText(ChoiceChip, 'Other'), findsNothing);
    isFine();

    // It is on the page, and staff can choose any other.
    await app.tap('Broken lamp');
    expect(find.widgetWithText(StatusChip, 'Other'), findsOneWidget);
    await app.tap('Change status');
    expect(find.byType(MenuItemButton), findsNWidgets(4));
    expect(find.widgetWithText(MenuItemButton, 'Other'), findsNothing);
    isFine();
    await app.tap(find.widgetWithText(MenuItemButton, 'Resolved'));
    await app.tap('Save');
    expect(find.widgetWithText(StatusChip, 'Resolved'), findsOneWidget);
    expect((await app.session.client.report(id)).status, ReportStatus.resolved);
  });

  testWidgets('a notice that this version does not know shows what it says', (tester) async {
    final app = await Harness.start(tester, name: 'Ann', server: _NewerServer());
    final report = await app.session.client.reportProblem('Hole');
    final staff = await app.server.join('Mo', role: Role.moderator);
    await staff.removeReport(report.id, reason: 'See the other one');
    await app.openPage(const NoticesScreen());
    expect(find.text('There is news about what you wrote:'), findsOneWidget);
    expect(find.text('“Hole”'), findsOneWidget);
    expect(find.text('Staff: See the other one'), findsOneWidget);
  });

  testWidgets('it is not there if no report has it', (tester) async {
    final server = _NewerServer();
    await server.join('Ben');
    addReport(server);
    final app = await Harness.start(tester, name: 'Ann', server: server);
    expect(find.byType(StatusMark), findsNWidgets(4));
    expect(find.text('Other'), findsNothing);
    await tester.tap(find.byIcon(Icons.map));
    await app.settle();
    await tester.pump(const Duration(milliseconds: 400));
    await app.settle();
    expect(find.bySemanticsLabel('Report, Pending'), findsOneWidget);
    expect(find.text('Other'), findsNothing);
  });

  testWidgets('an older server is said to be too old for what it does not know', (tester) async {
    final server = _OlderServer();
    final app = await Harness.start(tester, name: 'Ann', server: server);
    final report = await (await server.join('Ben')).reportProblem('Hole');
    final tooOld = find.textContaining('This app is newer than the CityFix server');
    await app.openPage(ReportScreen(id: report.id));
    await app.tap(find.byTooltip('More'));
    await app.tap('Block Ben');
    await app.tap(find.widgetWithText(FilledButton, 'Block'));
    expect(find.text('Ben is blocked'), findsNothing);
    expect(tooOld, findsOneWidget);
    expect(find.text('Hole'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await app.settle();

    await app.tap(find.byTooltip('More'));
    await app.tap('Report to staff');
    await app.tap('It is advertising or spam');
    await app.tap(find.widgetWithText(FilledButton, 'Send'));
    expect(tooOld, findsOneWidget);
    await app.tap('Cancel');
    final own = await app.session.client.reportProblem('Of Ann');
    final staff = await server.join('Mo', role: Role.moderator);
    await staff.setStatus(own.id, ReportStatus.inProgress);
    for (final page in const [RulesScreen(), BlockedScreen(), NoticesScreen()]) {
      await app.openPage(page);
      expect(tooOld, findsOneWidget);
      await tester.pageBack();
      await app.settle();
    }
    await app.openPage(const DeleteAccountScreen());
    await app.type('Password', 'password of Ann');
    await app.tap(find.byType(FilledButton));
    expect(tooOld, findsOneWidget);
  });
}
