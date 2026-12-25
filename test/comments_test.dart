import 'dart:async';

import 'package:cityfix/data/report_events.dart';
import 'package:cityfix/screens/report_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';
import 'support/reports.dart';
import 'support/sizes.dart';
import 'support/unsteady_server.dart';

final sendButton = find.byTooltip('Send');

/// The button that deletes the comment with this text.
Finder deleteButton(String text) => find.descendant(
  of: find.ancestor(of: find.text(text), matching: find.byType(Row)).first,
  matching: find.byTooltip(RegExp('^Delete comment of ')),
);

String typed(WidgetTester tester) =>
    tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text;

void main() {
  testAllSizes('fit with a keyboard', (tester, size, theme) async {
    final server = TestServer();
    final other = await server.join('Max');
    await other.rename(longName);
    final harness = await Harness.start(
      tester,
      name: 'Mo',
      role: Role.moderator,
      server: server,
      size: size,
      theme: theme,
    );
    final report = await other.reportProblem('Hole');
    for (var i = 1; i <= 35; i++) {
      final isLong = i % 8 == 0;
      await other.addComment(report.id, isLong ? longText.substring(0, 999) : 'Comment $i');
    }
    await harness.openPage(ReportScreen(id: report.id, report: report));
    tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.45);
    await harness.settle();
    final field = tester.getRect(find.byType(TextFormField));
    expect(field.bottom, lessThanOrEqualTo(size.height * 0.55));
    expect(sendButton.hitTestable(), findsOneWidget);
    await harness.type('Write a comment', longText);
    expect(tester.getRect(find.byType(TextFormField)).top, greaterThanOrEqualTo(56));
    expect(find.text('${longText.trim().length} of 1000'), findsOneWidget);
    await harness.tap(sendButton);
    expect(find.text('Please use at most 1000 characters'), findsOneWidget);
    expect(sendButton.hitTestable(), findsOneWidget);
    tester.view.resetViewInsets();
    await harness.settle();
    await harness.scrollTo(find.text('Comment 2'));
  });

  testWidgets('are as long as they look, also with emoji', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final report = await (await harness.server.join('Ben')).reportProblem('Hole');
    await harness.openPage(ReportScreen(id: report.id));
    await harness.type('Write a comment', '👩‍👩‍👧‍👦' * 1000);
    expect(find.text('1000 of 1000'), findsOneWidget);
    await harness.tap(sendButton);
    expect(find.text('Comments (1)'), findsOneWidget);
  });

  testWidgets('come newest first, each once, to the first of 45', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final ben = await harness.server.join('Ben');
    final report = await ben.reportProblem('Hole');
    for (var i = 1; i <= 45; i++) {
      await ben.addComment(report.id, 'Comment $i');
    }
    await harness.openPage(ReportScreen(id: report.id));
    expect(find.text('Comments (45)'), findsOneWidget);
    final found = <String>[];
    for (var i = 0; i < 60 && !found.contains('Comment 1'); i++) {
      for (final text in tester.widgetList<Text>(find.textContaining(RegExp(r'^Comment \d+$')))) {
        if (!found.contains(text.data)) found.add(text.data!);
      }
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -200));
      await harness.settle();
    }
    expect(found, [for (var i = 45; i >= 1; i--) 'Comment $i']);
    expect(harness.server.requests['GET /api/reports/${report.id}/comments'], 3);
  });

  testWidgets('appear at once when they are sent', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final ben = await harness.server.join('Ben');
    final report = await ben.reportProblem('Hole');
    for (var i = 1; i <= 30; i++) {
      await ben.addComment(report.id, 'Comment $i');
    }
    await harness.tap('Reports');
    await harness.tap('Hole');
    await harness.scrollTo(find.text('Comment 1'));
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.send)).onPressed, null);
    await harness.type('Write a comment', '  I saw it too  ');
    await harness.tap(sendButton);
    expect(find.text('I saw it too').hitTestable(), findsOneWidget);
    expect(find.text('Ann'), findsOneWidget);
    expect(typed(tester), isEmpty);
    expect(find.text('Comments (31)'), findsOneWidget);
    await tester.pageBack();
    await harness.settle();
    expect(find.widgetWithText(TextButton, '31'), findsOneWidget);
  });

  testWidgets('are sent once by two taps', (tester) async {
    final server = UnsteadyServer();
    final harness = await Harness.start(tester, name: 'Ann', server: server);
    final report = await harness.session.client.reportProblem('Hole');
    await harness.openPage(ReportScreen(id: report.id));
    await harness.type('Write a comment', 'Once');
    final wait = server.late['POST'] = Completer();
    await tester.tap(sendButton);
    await tester.pump();
    await tester.tap(sendButton);
    await tester.pump();
    wait.complete();
    await harness.settle();
    expect((await harness.session.client.comments(report.id)).items, hasLength(1));
    expect(find.text('Once'), findsOneWidget);
  });

  testWidgets('are there once when the answer got lost and they are sent again', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final report = await harness.session.client.reportProblem('Hole');
    await harness.openPage(ReportScreen(id: report.id));
    await harness.session.client.addComment(report.id, 'Only once');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 400));
    await harness.settle();
    expect(find.text('Only once'), findsOneWidget);
    await harness.type('Write a comment', 'Only once');
    await harness.tap(sendButton);
    expect(find.text('Only once'), findsOneWidget);
    expect(find.text('Comments (1)'), findsOneWidget);
  });

  testWidgets('stay in the field when they can not be sent', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final report = await harness.session.client.reportProblem('Hole');
    await harness.openPage(ReportScreen(id: report.id));
    await harness.type('Write a comment', 'I saw it too');
    harness.server.offline = true;
    await harness.tap(sendButton);
    expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
    expect(typed(tester), 'I saw it too');
    harness.server.offline = false;
    await harness.tap(sendButton);
    expect(find.textContaining("Can't reach CityFix"), findsNothing);
    expect(typed(tester), isEmpty);
  });

  testWidgets('that are not sent yet are not lost without a question', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final report = await harness.session.client.reportProblem('Hole');
    Future<void> goBack() async {
      await tester.pageBack();
      await harness.settle();
    }

    await harness.openPage(ReportScreen(id: report.id));
    await harness.type('Write a comment', 'I saw it too');
    await goBack();
    await harness.tap('Cancel');
    expect(typed(tester), 'I saw it too');
    await harness.tap(sendButton);
    await goBack();
    expect(find.byType(ReportScreen), findsNothing, reason: 'it is sent');

    await harness.openPage(ReportScreen(id: report.id));
    await harness.type('Write a comment', 'Never mind');
    await goBack();
    await harness.tap('Leave');
    expect(find.byType(ReportScreen), findsNothing);
  });

  testWidgets('that are on their way are not said to be lost', (tester) async {
    final server = UnsteadyServer();
    final harness = await Harness.start(tester, name: 'Ann', server: server);
    final report = await harness.session.client.reportProblem('Hole');
    await harness.openPage(ReportScreen(id: report.id));
    await harness.type('Write a comment', 'Mine');
    final sent = server.late['POST'] = Completer();
    await tester.tap(sendButton);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('What you entered here will be lost.'), findsNothing);
    expect(find.textContaining('still being sent'), findsOneWidget);
    sent.complete();
    await harness.settle();
  });

  testWidgets('of the user can be deleted, those of others not', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final ben = await harness.server.join('Ben');
    final report = await ben.reportProblem('Hole');
    await ben.addComment(report.id, 'From Ben');
    await harness.session.client.addComment(report.id, 'From Ann');
    await harness.openPage(ReportScreen(id: report.id));
    expect(find.byTooltip(RegExp('^Delete comment')), findsOneWidget);
    await harness.tap(deleteButton('From Ann'));
    await harness.tap('Cancel');
    expect(find.text('From Ann'), findsOneWidget);
    await harness.tap(deleteButton('From Ann'));
    await harness.tap('Delete');
    expect(find.text('From Ann'), findsNothing);
    expect(find.text('From Ben'), findsOneWidget);
    expect(find.text('Comments (1)'), findsOneWidget);
  });

  testWidgets('of anyone can be deleted by staff, also when they are gone already', (tester) async {
    final harness = await Harness.start(tester, name: 'Mo', role: Role.moderator);
    final ben = await harness.server.join('Ben');
    final report = await ben.reportProblem('Hole');
    await ben.addComment(report.id, 'First');
    final second = await ben.addComment(report.id, 'Second');
    await harness.openPage(ReportScreen(id: report.id));
    await harness.tap(deleteButton('First'));
    await harness.type('Reason', 'Spam');
    await harness.tap('Delete');
    expect(find.text('First'), findsNothing);
    await ben.removeComment(second.id);
    await harness.tap(deleteButton('Second'));
    await harness.type('Reason', 'Spam');
    await harness.tap('Delete');
    expect(find.text('Second'), findsNothing);
    expect(find.text('No comments yet.'), findsOneWidget);
    expect(find.text('Comments (0)'), findsOneWidget);
  });

  testWidgets('have buttons that say to a screen reader whose they are', (tester) async {
    final harness = await Harness.start(tester, name: 'Mo', role: Role.moderator);
    final ben = await harness.server.join('Ben');
    final report = await ben.reportProblem('Hole');
    await ben.addComment(report.id, 'From Ben');
    await (await harness.server.join('Cleo')).addComment(report.id, 'From Cleo');
    await harness.session.client.addComment(report.id, 'From Mo');
    await harness.openPage(ReportScreen(id: report.id));
    final buttons = find.semantics.byPredicate(
      (node) => node.tooltip.contains('comment of') || node.tooltip.startsWith('More'),
    );
    expect(
      buttons.evaluate().map((node) => node.tooltip),
      unorderedEquals([
        'More',
        'Delete comment of Mo',
        for (final name in ['Ben', 'Cleo']) ...[
          'Delete comment of $name',
          'More about the comment of $name',
        ],
      ]),
    );
  });

  testWidgets('stay when they can not be deleted', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final report = await harness.session.client.reportProblem('Hole');
    await harness.session.client.addComment(report.id, 'Mine');
    await harness.openPage(ReportScreen(id: report.id));
    harness.server.offline = true;
    await harness.tap(deleteButton('Mine'));
    await harness.tap('Delete');
    expect(find.text('Mine'), findsOneWidget);
    expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
    harness.server.offline = false;
    await harness.tap(deleteButton('Mine'));
    await harness.tap('Delete');
    expect(find.text('Mine'), findsNothing);
  });

  testWidgets('come before the field for a new one with the keyboard too', (tester) async {
    final harness = await Harness.start(tester, name: 'Mo', role: Role.moderator);
    final ben = await harness.server.join('Ben');
    final report = await ben.reportProblem('Hole');
    for (var i = 1; i <= 6; i++) {
      await ben.addComment(report.id, 'Comment $i');
    }
    await harness.openPage(ReportScreen(id: report.id));
    final field = find.byType(EditableText);
    var buttons = 0;
    for (var i = 0; i < 20 && !tester.widget<EditableText>(field).focusNode.hasFocus; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await harness.settle();
      final at = FocusManager.instance.primaryFocus!.context!;
      final name = at.findAncestorWidgetOfExactType<Tooltip>()?.message;
      if (name == 'Delete comment of Ben') buttons++;
    }
    expect(buttons, 6);
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
  });

  testWidgets('open from the number on the card', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann', size: const Size(360, 640));
    final ben = await harness.server.join('Ben');
    final report = await ben.reportProblem('Hole', photo: onePixel);
    for (var i = 1; i <= 30; i++) {
      await ben.addComment(report.id, 'Comment $i');
    }
    await harness.tap('Reports');
    await harness.tap(find.byTooltip('Comments'));
    expect(find.text('Comment 30').hitTestable(), findsOneWidget);
  });

  testWidgets('of others come with a pull', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final ben = await harness.server.join('Ben');
    final report = await ben.reportProblem('Hole');
    await harness.openPage(ReportScreen(id: report.id));
    expect(find.text('No comments yet.'), findsOneWidget);
    await ben.addComment(report.id, 'New');
    await harness.pull();
    expect(find.text('New'), findsOneWidget);
    expect(find.text('Comments (1)'), findsOneWidget);
  });

  testWidgets('of others come when their number changes', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final ben = await harness.server.join('Ben');
    final report = await ben.reportProblem('Hole');
    await harness.openPage(ReportScreen(id: report.id));
    await ben.addComment(report.id, 'New');
    // The answer to a vote has the number too.
    await harness.tap(find.byTooltip('Vote for this'));
    await harness.scrollTo(find.text('New'));
    expect(find.text('Comments (1)'), findsOneWidget);

    await ben.addComment(report.id, 'Newer');
    harness.read<ReportEvents>().changed();
    await harness.settle();
    expect(find.text('Comments (2)'), findsOneWidget);
    expect(find.text('Newer'), findsOneWidget);
  });

  testWidgets('count once when the answer got lost', (tester) async {
    final server = UnsteadyServer();
    final harness = await Harness.start(tester, name: 'Ann', server: server);
    final report = await harness.session.client.reportProblem('Hole');
    await harness.openPage(ReportScreen(id: report.id));
    await harness.type('Write a comment', 'Only once');
    server.lost = 'POST';
    await harness.tap(sendButton);
    server.lost = null;
    expect(find.text('Comments (0)'), findsOneWidget);
    await harness.tap(sendButton);
    expect(find.text('Comments (1)'), findsOneWidget);
    expect(find.text('Only once'), findsOneWidget);
  });

  testWidgets('count once when the page loads again before the answer', (tester) async {
    final server = UnsteadyServer();
    final harness = await Harness.start(tester, name: 'Ann', server: server);
    final report = await harness.session.client.reportProblem('Hole');
    await harness.openPage(ReportScreen(id: report.id));
    await harness.type('Write a comment', 'Mine');
    final sent = server.late['POST'] = Completer();
    await tester.tap(sendButton);
    await tester.pump();
    server.late.remove('POST');
    // The report is there again, with the new number, but the comments are not.
    final comments = server.late['/comments'] = Completer();
    harness.read<ReportEvents>().changed();
    await tester.pump(const Duration(milliseconds: 100));
    sent.complete();
    await tester.pump(const Duration(milliseconds: 100));
    comments.complete();
    await harness.settle();
    expect(find.text('Mine'), findsOneWidget);
    expect(find.text('Comments (1)'), findsOneWidget);

    final deleted = server.late['DELETE'] = Completer();
    await harness.tap(deleteButton('Mine'));
    await harness.tap('Delete');
    await harness.pull();
    expect(find.text('Comments (0)'), findsOneWidget);
    deleted.complete();
    await harness.settle();
    expect(find.text('Comments (0)'), findsOneWidget);
  });

  testWidgets('count all when the answer comes after the page was left', (tester) async {
    final server = UnsteadyServer();
    final harness = await Harness.start(tester, name: 'Ann', server: server);
    final report = await harness.session.client.reportProblem('Hole');
    await harness.openPage(ReportScreen(id: report.id));
    await harness.type('Write a comment', 'First');
    final sent = server.late['POST'] = Completer();
    await tester.tap(sendButton);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    await harness.tap('Leave');
    server.late.clear();
    await harness.openPage(ReportScreen(id: report.id));
    await harness.type('Write a comment', 'Second');
    await harness.tap(sendButton);
    expect(find.text('Comments (2)'), findsOneWidget);
    sent.complete();
    await harness.settle();
    expect(find.text('Comments (2)'), findsOneWidget);
  });

  testWidgets('to a report that is gone lead back', (tester) async {
    final harness = await Harness.start(tester, name: 'Ann');
    final ben = await harness.server.join('Ben');
    final report = await ben.reportProblem('Hole');
    await harness.tap('Reports');
    await harness.tap('Hole');
    await ben.removeReport(report.id);
    await harness.type('Write a comment', 'Hello?');
    await harness.tap(sendButton);
    expect(find.byType(ReportScreen), findsNothing);
    expect(find.text('This report is no longer there'), findsOneWidget);
    expect(find.text('Hole'), findsNothing);
  });
}
