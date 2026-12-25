import 'dart:async';

import 'package:cityfix/data/report_events.dart';
import 'package:cityfix/screens/flagged_screen.dart';
import 'package:cityfix/screens/login_screen.dart';
import 'package:cityfix/screens/person_screen.dart';
import 'package:cityfix/screens/report_screen.dart';
import 'package:cityfix/screens/suspended_screen.dart';
import 'package:cityfix/widgets/status_chip.dart';
import 'package:cityfix/widgets/status_mark.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/contrast.dart';
import 'support/harness.dart';
import 'support/reports.dart';
import 'support/rows.dart';
import 'support/sizes.dart';
import 'support/unsteady_server.dart';

final _dialog = find.byType(AlertDialog);
final _offline = find.textContaining("Can't reach CityFix");

/// The button of the dialog that does it.
final _doIt = find.descendant(of: _dialog, matching: find.byType(FilledButton));

/// The number at the last tab, for what is new there.
Finder _mark(String number) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(number));

Matcher _refused(int statusCode) =>
    throwsA(isA<ApiException>().having((error) => error.statusCode, 'status', statusCode));

extension on Harness {
  Future<void> choose(ReportStatus status) async {
    await tap('Change status');
    await tap(find.widgetWithText(MenuItemButton, const EnglishTexts().status(status)));
  }

  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await settle();
  }

  /// The server ends the session, and the same user is back.
  Future<void> logInAgain(String name) async {
    server.db.execute('DELETE FROM sessions');
    await session.refresh();
    await settle();
    expect(find.byType(LoginScreen), findsOneWidget);
    await session.login(email: '${name.toLowerCase()}@example.org', password: 'password of $name');
    await settle();
  }

  /// What the user has typed into the dialog.
  String get typed => tester
      .widget<EditableText>(find.descendant(of: _dialog, matching: find.byType(EditableText)))
      .controller
      .text;

  /// The card with this text.
  Finder on(String text, String button) => find.descendant(
    of: find.ancestor(of: find.text(text), matching: find.byType(Card)),
    matching: find.text(button),
  );
}

void main() {
  group('Another status', () {
    testWidgets('can have a note, which everyone reads', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      final ben = await app.server.join('Ben');
      final report = await ben.reportProblem('Hole');
      await app.openPage(ReportScreen(id: report.id));
      await app.choose(ReportStatus.inProgress);
      expect(find.descendant(of: _dialog, matching: find.text('In progress')), findsOneWidget);
      expect(find.textContaining('for everyone who can see the report'), findsOneWidget);
      await app.tap('Save');
      expect(find.widgetWithText(StatusChip, 'In progress'), findsOneWidget);
      await app.choose(ReportStatus.resolved);
      await app.type('Note', '  Repaired this morning ');
      await app.tap('Save');
      expect(find.text('Repaired this morning'), findsOneWidget);
      final changes = (await ben.report(report.id)).changes!;
      expect([for (final change in changes) change.note], [null, 'Repaired this morning']);
      expect((await ben.notices()).notices.first.note, 'Repaired this morning');
    });

    testWidgets('is not set when staff cancel', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      final report = await (await app.server.join('Ben')).reportProblem('Hole');
      await app.openPage(ReportScreen(id: report.id));
      await app.choose(ReportStatus.resolved);
      await app.tap('Cancel');
      expect(find.widgetWithText(StatusChip, 'Pending'), findsOneWidget);
      expect((await app.session.client.report(report.id)).changes, isEmpty);
      // The buttons work again.
      await app.choose(ReportStatus.resolved);
      expect(_dialog, findsOneWidget);
    });

    testWidgets('needs a reason if it is a rejection', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      final report = await (await app.server.join('Ben')).reportProblem('Hole');
      await app.openPage(ReportScreen(id: report.id));
      app.server.requests.clear();
      await app.choose(ReportStatus.rejected);
      await app.tap('Save');
      expect(find.text('Please say why'), findsOneWidget);
      await app.type('Reason', '   ');
      expect(find.text('Please say why'), findsOneWidget);
      await app.type('Reason', 'x' * 501);
      expect(find.text('Please use at most 500 characters'), findsOneWidget);
      await app.tap('Save');
      expect(app.server.requests, isEmpty);
      await app.type('Reason', 'Not our road');
      await app.tap('Save');
      expect(_dialog, findsNothing);
      expect(find.text('Not our road'), findsOneWidget);
      expect(find.widgetWithText(StatusChip, 'Rejected'), findsOneWidget);
    });
  });

  group('What happened to a report', () {
    Future<Report> rejected(TestServer server) async {
      final report = await (await server.join('Ben')).reportProblem('Hole');
      final mia = await server.join('Mia', role: Role.moderator);
      await mia.setStatus(report.id, ReportStatus.inProgress, note: 'We have a look');
      await mia.setStatus(report.id, ReportStatus.resolved);
      return report;
    }

    testWidgets('is there for everyone, newest first, and who did it for staff', (tester) async {
      for (final role in [Role.user, Role.moderator]) {
        final app = await Harness.start(tester, name: 'Ann', role: role);
        final report = await rejected(app.server);
        await app.openPage(ReportScreen(id: report.id));
        final start = find.textContaining('In progress · ');
        final end = find.textContaining('Resolved · ');
        expect(tester.getTopLeft(end).dy, lessThan(tester.getTopLeft(start).dy));
        expect(find.text('We have a look'), findsOneWidget);
        expect(find.textContaining('by Mia'), role.isStaff ? findsNWidgets(2) : findsNothing);
        expect(find.textContaining('Resolved on'), findsNothing, reason: 'that says the same');
      }
    });

    testWidgets('takes no room if there is nothing', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      await app.server.join('Ben');
      final id = addReport(app.server, status: ReportStatus.resolved);
      await app.openPage(ReportScreen(id: id));
      expect(find.byType(StatusMark), findsNothing);
      expect(find.textContaining('Resolved on'), findsOneWidget);
    });

    testWidgets('is no news to the lists when the page has loaded it', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      await rejected(app.server);
      await app.tap('Reports');
      var news = 0;
      app.read<ReportEvents>().addListener(() => news++);
      await app.tap('Hole');
      expect(find.text('We have a look'), findsOneWidget);
      expect(news, 0);
    });
  });

  group('A reason', () {
    /// Opens the question for each of the things that need one.
    final questions = <String, Future<void> Function(Harness app, Report report)>{
      'a rejection': (app, report) async {
        await app.openPage(ReportScreen(id: report.id));
        await app.choose(ReportStatus.rejected);
      },
      'deleting a report': (app, report) async {
        await app.openPage(ReportScreen(id: report.id));
        await app.tap(find.byTooltip('Delete this report'));
      },
      'deleting a comment': (app, report) async {
        await app.openPage(ReportScreen(id: report.id));
        await app.tap(find.byTooltip('Delete comment of Ben'));
      },
      'deleting what was reported to staff': (app, report) async {
        await app.openPage(const FlaggedScreen());
        await app.tap('Delete');
      },
      'suspending somebody': (app, report) async {
        await app.openPage(PersonScreen(report.author.id));
        await app.tap('Suspend');
      },
    };
    for (final MapEntry(key: what, value: open) in questions.entries) {
      testWidgets('for $what is needed, and not lost without a network', (tester) async {
        final app = await Harness.start(tester, name: 'Mo', role: Role.admin);
        final ben = await app.server.join('Ben');
        final report = await ben.reportProblem('Hole');
        await ben.addComment(report.id, 'Hello');
        await (await app.server.join('Cleo')).flag(report.id, reason: FlagReason.spam);
        await open(app, report);
        app.server.requests.clear();
        await app.tap(_doIt);
        expect(find.text('Please say why'), findsOneWidget);
        expect(app.server.requests, isEmpty);

        await app.type('Reason', 'Not for here');
        app.goOffline();
        await app.tap(_doIt);
        expect(find.descendant(of: _dialog, matching: _offline), findsOneWidget);
        expect(app.typed, 'Not for here');
        // Nor by a tap next to it.
        await tester.tapAt(const Offset(5, 5));
        await app.settle();
        expect(app.typed, 'Not for here');
        app.goOnline();
        await app.tap(_doIt);
        expect(_dialog, findsNothing);
        expect(_offline, findsNothing);
        expect(
          app.server.db
              .select('''
            SELECT note FROM notices WHERE note IS NOT NULL
            UNION ALL SELECT suspended FROM users WHERE suspended IS NOT NULL
          ''')
              .single
              .values,
          ['Not for here'],
        );
      });

      testWidgets('for $what can be given after a new login, and asks before it is lost', (
        tester,
      ) async {
        final app = await Harness.start(tester, name: 'Mo', role: Role.admin);
        final ben = await app.server.join('Ben');
        final report = await ben.reportProblem('Hole');
        await ben.addComment(report.id, 'Hello');
        await (await app.server.join('Cleo')).flag(report.id, reason: FlagReason.spam);
        await open(app, report);
        await app.type('Reason', 'Not for here');
        // Somebody types an address into the browser.
        await tester.binding.handlePushRoute('/map');
        await app.settle();
        expect(find.text('Leave this page?'), findsOneWidget);
        await app.tap(find.text('Cancel').last);
        expect(app.typed, 'Not for here');
        await app.tap('Cancel');
        expect(find.text('Leave this page?'), findsOneWidget);
        await app.tap(find.text('Cancel').last);
        expect(app.typed, 'Not for here');

        // The app finds out by itself, and not by what the question sends.
        await app.logInAgain('Mo');
        expect(app.typed, 'Not for here');
        await app.tap(_doIt);
        expect(_dialog, findsNothing);
        expect(
          app.server.db.select('''
            SELECT 1 FROM notices WHERE note IS NOT NULL
            UNION ALL SELECT 1 FROM users WHERE suspended IS NOT NULL
          '''),
          hasLength(1),
        );
      });
    }

    testWidgets('leaves nothing open for a report that went while another one was looked at', (
      tester,
    ) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      final ben = await app.server.join('Ben');
      final report = await ben.reportProblem('Hole');
      final other = await ben.reportProblem('The same hole');
      await app.openPage(ReportScreen(id: report.id));
      await app.choose(ReportStatus.rejected);
      await app.type('Reason', 'Twice');
      await tester.binding.handlePushRoute('/report/${other.id}');
      await app.settle();
      await ben.removeReport(report.id);
      app.read<ReportEvents>().changed();
      await app.settle();
      await app.back();
      if (_dialog.evaluate().isNotEmpty) await app.tap(_doIt);
      expect(_dialog, findsNothing);
      expect(find.text('This report is no longer there'), findsOneWidget);
    });

    testWidgets('is sent once, and the question stays until there is an answer', (tester) async {
      final server = UnsteadyServer();
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator, server: server);
      final report = await (await server.join('Ben')).reportProblem('Hole');
      await app.openPage(ReportScreen(id: report.id));
      await app.choose(ReportStatus.rejected);
      await app.type('Reason', 'Not our road');
      final wait = server.late['PUT'] = Completer();
      server.requests.clear();
      await tester.tap(_doIt);
      await tester.pump();
      await tester.tap(_doIt);
      await tester.tap(find.text('Cancel'));
      await tester.binding.handlePopRoute();
      // One frame to start closing, and one after which it would be gone.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(_dialog, findsOneWidget);
      wait.complete();
      await app.settle();
      expect(_dialog, findsNothing);
      expect(server.requests['PUT /api/reports/${report.id}/status'], 1);
      expect(find.widgetWithText(StatusChip, 'Rejected'), findsOneWidget);
    });

    testWidgets('is still there after the user had to log in again', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      final report = await (await app.server.join('Ben')).reportProblem('Hole');
      await app.openPage(ReportScreen(id: report.id));
      await app.choose(ReportStatus.rejected);
      await app.type('Reason', 'Not our road');
      app.server.db.execute('DELETE FROM sessions');
      await app.tap(_doIt);
      expect(find.byType(LoginScreen), findsOneWidget);
      await app.session.login(email: 'mo@example.org', password: 'password of Mo');
      await app.settle();
      expect(app.typed, 'Not our road');
      await app.tap(_doIt);
      expect(find.widgetWithText(StatusChip, 'Rejected'), findsOneWidget);
    });

    testWidgets('is for nothing if the report has gone, and the page says so', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      final ben = await app.server.join('Ben');
      final report = await ben.reportProblem('Hole');
      await app.openPage(ReportScreen(id: report.id));
      await app.tap(find.byTooltip('Delete this report'));
      await app.type('Reason', 'Spam');
      await ben.removeReport(report.id);
      await app.tap(_doIt);
      expect(_dialog, findsNothing);
      expect(find.byType(ReportScreen), findsNothing);
      expect(find.text('This report is no longer there'), findsOneWidget);
    });

    testWidgets('is not asked of staff for what they wrote themselves', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      final mine = app.session.client;
      final report = await mine.reportProblem('Hole');
      await mine.addComment(report.id, 'Hello');
      await app.openPage(ReportScreen(id: report.id));
      for (final button in ['Delete comment of Mo', 'Delete this report']) {
        await app.tap(find.byTooltip(button));
        expect(find.descendant(of: _dialog, matching: find.byType(TextField)), findsNothing);
        await app.tap(_doIt);
      }
      expect(find.byType(ReportScreen), findsNothing);
      expect((await mine.reports(mine: true)).items, isEmpty);
    });
  });

  group('What people have reported to staff', () {
    /// Dan has written the report and the comment that Ann and Cleo don't like.
    Future<({Report report, Comment comment, CityFixClient dan})> flag(TestServer server) async {
      final dan = await server.join('Dan');
      final [ann, cleo] = [await server.join('Ann'), await server.join('Cleo')];
      final report = await dan.reportProblem('Cheap watches');
      final comment = await dan.addComment(report.id, 'Call now');
      await ann.flag(report.id, reason: FlagReason.spam);
      await cleo.flag(report.id, reason: FlagReason.other, note: 'He is everywhere');
      await ann.flag(report.id, comment: comment.id, reason: FlagReason.offensive);
      await cleo.flag(report.id, comment: comment.id, reason: FlagReason.offensive, note: 'Rude');
      return (report: report, comment: comment, dan: dan);
    }

    Future<Harness> start(WidgetTester tester, {Role role = Role.moderator}) async {
      final server = UnsteadyServer();
      await flag(server);
      final app = await Harness.start(tester, name: 'Mo', role: role, server: server);
      await app.tap('Profile');
      return app;
    }

    testWidgets('is a line in their profile, with the number, and a mark at the tab', (
      tester,
    ) async {
      final app = await start(tester);
      expect(find.text('2 to look at'), findsOneWidget);
      expect(_mark('2'), findsOneWidget);
      await app.tap('Reported to staff');
      expect(find.byType(FlaggedScreen), findsOneWidget);
      expect(find.text('It insults or threatens somebody (2)'), findsOneWidget);
      expect(find.text('“Rude”'), findsOneWidget);
      expect(find.text('Call now'), findsOneWidget);
      expect(find.text('Comment on this report: “Cheap watches”'), findsOneWidget);
      for (final button in ['Nothing wrong', 'Open report', 'Delete']) {
        expect(find.bySemanticsLabel('$button: comment of Dan'), findsOneWidget);
      }
      await app.scrollTo(app.on('Cheap watches', 'Delete'));
      for (final button in ['Nothing wrong', 'Open report', 'Delete']) {
        expect(find.bySemanticsLabel('$button: report of Dan'), findsOneWidget);
      }
      expect(find.text('It is advertising or spam (1)'), findsOneWidget);
      expect(find.text('Something else (1)'), findsOneWidget);
      expect(find.text('“He is everywhere”'), findsOneWidget);
    });

    testWidgets('is nothing for others', (tester) async {
      await start(tester, role: Role.user);
      expect(find.text('Notices'), findsOneWidget);
      expect(find.text('Reported to staff'), findsNothing);
      expect(find.text('Suspended people'), findsNothing);
      expect(_mark('2'), findsNothing);
    });

    testWidgets('says that there is nothing, until it is pulled', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      await app.tap('Profile');
      expect(find.text('Nothing to look at'), findsOneWidget);
      await app.tap('Reported to staff');
      expect(find.textContaining('Nothing to look at. When somebody'), findsOneWidget);
      await flag(app.server);
      await app.pull();
      expect(find.text('Call now'), findsOneWidget);
      await app.back();
      expect(find.text('2 to look at'), findsOneWidget);
    });

    testWidgets('goes if nothing is wrong, after a question', (tester) async {
      final app = await start(tester);
      await app.tap('Reported to staff');
      await app.tap(app.on('Call now', 'Nothing wrong'));
      await app.tap('Cancel');
      expect((await app.session.client.flagged()).items, hasLength(2));
      expect(find.text('Call now'), findsOneWidget);
      await app.tap(app.on('Call now', 'Nothing wrong'));
      await app.tap(_doIt);
      expect(find.text('Call now'), findsNothing);
      expect(find.text('Cheap watches'), findsOneWidget);
      await app.back();
      expect(find.text('1 to look at'), findsOneWidget);
      expect(_mark('1'), findsOneWidget);
      expect(app.server.db.select('SELECT text FROM comments').single.values, ['Call now']);
    });

    testWidgets('can be deleted, and all about it goes too', (tester) async {
      final app = await start(tester);
      await app.tap('Reported to staff');
      await app.tap(app.on('Call now', 'Delete'));
      await app.type('Reason', 'Be kind');
      await app.tap(_doIt);
      expect(find.text('Call now'), findsNothing);
      await flagAgain(app.server);
      await app.pull();
      expect(find.text('Call me'), findsOneWidget);
      await app.scrollTo(app.on('Cheap watches', 'Delete'));
      await app.tap(app.on('Cheap watches', 'Delete'));
      expect(find.textContaining('Its comments and votes go with it'), findsOneWidget);
      await app.type('Reason', 'Spam');
      await app.tap(_doIt);
      expect(find.byType(Card), findsNothing);
      expect(find.textContaining('Nothing to look at'), findsOneWidget);
      await app.back();
      expect(find.text('Nothing to look at'), findsOneWidget);
      expect(_mark('1'), findsNothing);
      expect(app.server.db.select('SELECT id FROM reports'), isEmpty);
    });

    testWidgets('goes from the list when it is deleted on its page', (tester) async {
      final app = await start(tester);
      await app.tap('Reported to staff');
      await app.tap(app.on('Call now', 'Open report'));
      expect(find.byType(ReportScreen), findsOneWidget);
      await app.tap(find.byTooltip('Delete comment of Dan'));
      await app.type('Reason', 'Be kind');
      await app.tap(_doIt);
      await app.back();
      expect(find.byType(FlaggedScreen), findsOneWidget);
      expect(find.text('Call now'), findsNothing);
      expect(find.text('Cheap watches'), findsOneWidget);
      await app.back();
      expect(find.text('1 to look at'), findsOneWidget);
    });

    testWidgets('goes when somebody else was faster', (tester) async {
      final app = await start(tester);
      await app.tap('Reported to staff');
      await app.tap(app.on('Call now', 'Delete'));
      await app.type('Reason', 'Be kind');
      app.server.db.execute('DELETE FROM reports');
      await app.tap(_doIt);
      expect(_dialog, findsNothing);
      expect(find.byType(Card), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('can be settled after a new login', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      final report = await (await app.server.join('Ben')).reportProblem('Hole');
      await (await app.server.join('Cleo')).flag(report.id, reason: FlagReason.spam);
      await app.openPage(const FlaggedScreen());
      await app.tap('Nothing wrong');
      await app.logInAgain('Mo');
      await app.tap(_doIt);
      expect(find.text('Hole'), findsNothing);
      expect(app.server.db.select('SELECT id FROM flags'), isEmpty);
    });

    testWidgets('that the user wrote needs no reason', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      final report = await app.session.client.reportProblem('Hole');
      await (await app.server.join('Ann')).flag(report.id, reason: FlagReason.wrong);
      await app.openPage(const FlaggedScreen());
      expect(find.text('It is not true, or in the wrong place (1)'), findsOneWidget);
      await app.tap('Delete');
      expect(find.byType(TextField), findsNothing);
      await app.tap(_doIt);
      expect(find.byType(Card), findsNothing);
    });

    testWidgets('can be tried again without a network, and stays as it was', (tester) async {
      final app = await start(tester);
      app.goOffline();
      await app.tap('Reported to staff');
      expect(_offline, findsOneWidget);
      app.goOnline();
      await app.tap('Try again');
      expect(find.text('Call now'), findsOneWidget);
      app.goOffline();
      await app.pull();
      expect(_offline, findsOneWidget);
      expect(find.text('Call now'), findsOneWidget);
      await app.tap(app.on('Call now', 'Nothing wrong'));
      await app.tap(_doIt);
      expect(find.text('Call now'), findsOneWidget);
      app.goOnline();
      // The message goes.
      await tester.pump(const Duration(seconds: 5));
      await app.pull();
      expect(_offline, findsNothing);
      await app.tap(app.on('Call now', 'Nothing wrong'));
      await app.tap(_doIt);
      expect(find.text('Call now'), findsNothing);
    });

    testWidgets('has its buttons off while something is done to it', (tester) async {
      final app = await start(tester);
      await app.tap('Reported to staff');
      final wait = (app.server as UnsteadyServer).late['DELETE'] = Completer();
      await app.tap(app.on('Call now', 'Nothing wrong'));
      await tester.tap(_doIt);
      await tester.pump(const Duration(seconds: 1));
      for (final button in ['Nothing wrong', 'Delete']) {
        final finder = find.ancestor(
          of: app.on('Call now', button),
          matching: find.byType(TextButton),
        );
        expect(tester.widget<TextButton>(finder).onPressed, isNull);
      }
      wait.complete();
      await app.settle();
      expect(find.text('Call now'), findsNothing);
    });

    testWidgets('comes page after page', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      final ann = await app.server.join('Ann');
      await app.server.join('Ben');
      for (var i = 1; i <= 25; i++) {
        await ann.flag(addReport(app.server, description: 'No. $i.'), reason: FlagReason.spam);
      }
      await app.openPage(const FlaggedScreen());
      expect(find.text('No. 25.'), findsOneWidget);
      await app.scrollTo(find.text('No. 1.'));
    });

    testWidgets('is refused to who is none of the staff any more', (tester) async {
      final app = await start(tester);
      await app.tap('Reported to staff');
      await app.tap(app.on('Call now', 'Delete'));
      await app.type('Reason', 'Be kind');
      app.server.db.execute("UPDATE users SET role = 'user'");
      await app.tap(_doIt);
      expect(_dialog, findsNothing);
      expect(find.textContaining("can't do that"), findsOneWidget);
      await app.back();
      expect(find.text('Reported to staff'), findsNothing);
    });
  });

  group('A person', () {
    /// Dan has written a report and a comment, and Eve is one of the staff.
    Future<(Harness, Report)> start(WidgetTester tester, {Role role = Role.admin}) async {
      final app = await Harness.start(tester, name: 'Mo', role: role);
      final dan = await app.server.join('Dan', ago: const Duration(days: 3));
      final report = await dan.reportProblem('Cheap watches');
      await dan.addComment(report.id, 'Call now');
      final eve = await app.server.join('Eve', role: Role.moderator);
      await eve.addComment(report.id, 'Hello');
      await app.tap('Reports');
      await app.tap('Cheap watches');
      return (app, report);
    }

    testWidgets('is a tap away from what they wrote, for admins', (tester) async {
      final (app, _) = await start(tester);
      final names = find.text('Dan');
      expect(names, findsNWidgets(2));
      for (final name in [names.first, names.last, find.text('D').last]) {
        await app.scrollTo(name);
        await tester.tap(name);
        await app.settle();
        expect(find.text('dan@example.org'), findsOneWidget);
        expect(find.bySemanticsLabel('dan@example.org'), findsOneWidget);
        expect(find.textContaining('Registered on '), findsOneWidget);
        expect(find.text('1 report, 1 comment'), findsOneWidget);
        await app.back();
      }
      await app.tap('Eve');
      expect(find.byType(PersonScreen), findsNothing, reason: 'she is one of the staff');
    });

    testWidgets('is only a name for everyone else', (tester) async {
      for (final role in [Role.user, Role.moderator]) {
        final (app, _) = await start(tester, role: role);
        await app.tap(find.text('Dan').first);
        await app.tap(find.text('Dan').last);
        expect(find.byType(PersonScreen), findsNothing);
      }
    });

    testWidgets('can be suspended with all that they wrote, and let back in', (tester) async {
      final (app, _) = await start(tester);
      Future<Account> login() =>
          app.server.client().login(email: 'dan@example.org', password: 'password of Dan');
      await app.tap(find.text('Dan').first);
      await app.tap('Suspend');
      expect(find.text('Suspend Dan?'), findsOneWidget);
      await app.type('Reason', 'Advertising');
      await app.tap(find.byType(Switch));
      await app.tap(_doIt);
      expect(find.byType(PersonScreen), findsOneWidget);
      expect(find.text('Suspended: Advertising'), findsOneWidget);
      expect(find.text('0 reports, 0 comments'), findsOneWidget);
      expect(find.text('Suspend'), findsNothing);
      await expectLater(login(), _refused(403));

      await app.tap('Let them back in');
      expect(find.textContaining('Suspended: '), findsNothing);
      expect(find.text('Suspend'), findsOneWidget);
      await login();
      // The page of the report has gone too.
      await app.back();
      expect(find.byType(ReportScreen), findsNothing);
      expect(find.text('Cheap watches'), findsNothing);
    });

    testWidgets('can be suspended, and what they wrote stays', (tester) async {
      final (app, report) = await start(tester);
      final dan = app.server.db.select("SELECT id FROM users WHERE name = 'Dan'").single;
      final other = await (await app.server.join('Ben')).reportProblem('Hole');
      app.server.db.execute('INSERT INTO votes VALUES (?, ?)', [other.id, dan['id']]);
      await app.tap(find.text('Dan').first);
      await app.tap('Suspend');
      await app.type('Reason', 'Fake votes');
      await app.tap(_doIt);
      expect(find.text('1 report, 1 comment'), findsOneWidget);
      await app.back();
      expect(tester.widget<ReportScreen>(find.byType(ReportScreen)).id, report.id);
      expect((await app.session.client.report(other.id)).votes, 0);
    });

    testWidgets('leaves the page of the report without their comments', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.admin);
      final report = await (await app.server.join('Ben')).reportProblem('Hole');
      await (await app.server.join('Dan')).addComment(report.id, 'Call now');
      await app.openPage(ReportScreen(id: report.id));
      await app.tap('Dan');
      await app.tap('Suspend');
      await app.type('Reason', 'Advertising');
      await app.tap(find.byType(Switch));
      await app.tap(_doIt);
      await app.back();
      expect(find.text('Hole'), findsOneWidget);
      expect(find.text('Call now'), findsNothing);
      expect(find.text('Comments (0)'), findsOneWidget);
    });

    testWidgets('who is one of the staff by now can not be suspended', (tester) async {
      final (app, _) = await start(tester);
      await app.tap(find.text('Dan').first);
      await app.tap('Suspend');
      await app.type('Reason', 'Advertising');
      app.server.db.execute("UPDATE users SET role = 'moderator' WHERE name = 'Dan'");
      await app.tap(_doIt);
      expect(_dialog, findsNothing);
      expect(find.text("Staff can't be suspended"), findsNWidgets(2));
      expect(find.text('Suspend'), findsNothing);
    });

    testWidgets('who is gone, or without a network, can be tried again', (tester) async {
      final (app, _) = await start(tester);
      app.goOffline();
      await app.tap(find.text('Dan').first);
      expect(_offline, findsOneWidget);
      app.goOnline();
      await app.tap('Try again');
      expect(find.text('dan@example.org'), findsOneWidget);
      app.server.db.execute("DELETE FROM users WHERE name = 'Dan'");
      await app.back();
      await app.openPage(const PersonScreen('nobody'));
      expect(find.text('This person is no longer there'), findsOneWidget);
    });

    testWidgets('who is suspended is in a list for admins', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.admin);
      final dan = await (await app.server.join('Dan')).me();
      await app.session.client.suspend(dan.id, reason: 'Advertising');
      await app.tap('Profile');
      await app.tap('Suspended people');
      expect(find.text('Advertising'), findsOneWidget);
      await app.tap('Dan');
      await app.tap('Let them back in');
      await app.back();
      expect(find.byType(SuspendedScreen), findsOneWidget);
      expect(find.text('Dan'), findsNothing);
      expect(find.text('Nobody is suspended.'), findsOneWidget);
    });

    testWidgets('who is suspended is nothing for moderators', (tester) async {
      final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
      await app.tap('Profile');
      expect(find.text('Reported to staff'), findsOneWidget);
      expect(find.text('Suspended people'), findsNothing);
    });
  });

  testAllSizes('every page for staff fits', (tester, size, theme) async {
    final semantics = tester.ensureSemantics();
    final server = TestServer();
    final dan = await server.join('Dan');
    await dan.rename(longName);
    final mia = await server.join('Mia', role: Role.moderator);
    await mia.rename('Wolfeschlegel' * 6);
    final reason = longText.substring(0, 499);
    final report = await dan.reportProblem(longText, address: longText, photo: onePixel);
    final comment = await dan.addComment(report.id, 'Oberweserdampfschiff' * 49);
    final other = await dan.reportProblem('Hole');
    await mia.setStatus(report.id, ReportStatus.rejected, note: reason);
    await mia.setStatus(report.id, ReportStatus.inProgress, note: 'x' * 500);
    for (final (index, flag) in FlagReason.values.indexed) {
      final user = await server.join('user$index');
      await user.flag(report.id, reason: flag, note: reason);
      await user.flag(report.id, comment: comment.id, reason: flag, note: 'x' * 500);
      await user.flag(other.id, reason: flag, note: 'Hm');
    }
    final app = await Harness.start(
      tester,
      name: 'Mo',
      role: Role.admin,
      server: server,
      size: size,
      theme: theme,
    );
    Future<void> look() async {
      expectReadable(tester);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }

    Future<void> refuse() async {
      await app.tap(_doIt);
      expect(find.text('Please say why').hitTestable(), findsOneWidget);
      tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.45);
      await app.settle();
      await app.type('Reason', reason);
      expect(_doIt.hitTestable(), findsOneWidget);
      tester.view.resetViewInsets();
      app.goOffline();
      await app.tap(_doIt);
      expect(find.descendant(of: _dialog, matching: _offline).hitTestable(), findsOneWidget);
      app.goOnline();
      await look();
    }

    await app.openPage(ReportScreen(id: report.id));
    await look();
    await app.choose(ReportStatus.rejected);
    await refuse();
    await app.tap('Cancel');
    await app.tap('Leave');
    await app.back();
    await app.openPage(const FlaggedScreen());
    await look();
    await app.scrollTo(app.on('Oberweserdampfschiff' * 49, 'Delete'));
    await look();
    await app.scrollTo(find.text(longText.trim()));
    app.goOffline();
    await app.pull();
    await look();
    app.goOnline();
    await app.back();
    await app.openPage(PersonScreen(report.author.id));
    await look();
    await app.tap('Suspend');
    await refuse();
    await app.tap(_doIt);
    await app.tap('Let them back in');
    await app.session.client.suspend(report.author.id, reason: reason);
    await app.back();
    await app.openPage(const SuspendedScreen());
    await look();
    semantics.dispose();
  });
}

/// Another comment that somebody doesn't like, on the report that is there.
Future<void> flagAgain(TestServer server) async {
  final gus = await server.join('Gus');
  final [report] = (await gus.reports()).items;
  final comment = await gus.addComment(report.id, 'Call me');
  await (await server.join('Hal')).flag(report.id, comment: comment.id, reason: FlagReason.private);
}
