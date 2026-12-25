import 'dart:io';

import 'package:cityfix/data/settings.dart';
import 'package:cityfix/screens/blocked_screen.dart';
import 'package:cityfix/screens/delete_account_screen.dart';
import 'package:cityfix/screens/edit_profile_screen.dart';
import 'package:cityfix/screens/flagged_screen.dart';
import 'package:cityfix/screens/notices_screen.dart';
import 'package:cityfix/screens/person_screen.dart';
import 'package:cityfix/screens/report_form_screen.dart';
import 'package:cityfix/screens/report_screen.dart';
import 'package:cityfix/screens/rules_screen.dart';
import 'package:cityfix/screens/suspended_screen.dart';
import 'package:cityfix/texts/malay.dart';
import 'package:cityfix/texts/texts.dart';
import 'package:cityfix/widgets/place.dart';
import 'package:cityfix/widgets/problem.dart';
import 'package:cityfix/widgets/trend_chart.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';
import 'support/reports.dart';
import 'support/rows.dart';

/// What looks like something that people read, but is not.
final _notForPeople = [
  // The name is the same in every language.
  RegExp(r'^CityFix$'),
  // How a date is written.
  RegExp(r'^[EdMyHm ,:]+$'),
  // What the database is asked.
  RegExp(r'^\s*(BEGIN|CREATE|DELETE|INSERT|PRAGMA|SELECT|UPDATE) '),
  // These are for whoever has a mistake in the code or reads the log.
  RegExp(
    r'^(Not the address of one|Nothing can wait here|The (session|removal) could not be kept: ·)$',
  ),
];

/// Two words, a word next to something that is put in, one with a capital letter, or a sentence.
final _forPeople = RegExp(r'[\w·][,.:;]? [A-Za-z]{2}|[A-Za-z]{2}[,.:;]? ·|^[A-Z][a-z]|[a-z][.!?]$');

void main() {
  group('no text is forgotten:', () {
    test('what people read is only in lib/texts', () {
      final found = <String>[];
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
        final path = file.path.replaceAll(r'\', '/');
        if (path.startsWith('lib/texts/')) continue;
        for (final (line, text) in _literalsIn(file.readAsStringSync())) {
          if (!_forPeople.hasMatch(text)) continue;
          if (!_notForPeople.any((other) => other.hasMatch(text))) found.add('$path:$line: $text');
        }
      }
      expect(found, isEmpty, reason: 'These belong in lib/texts');
    });

    test('and is recognized', () {
      const code = r"""
        // 'A comment'
        a('Vote', "Can't vote", r'\d', 'key', 'two words', '$count votes', 'by ${who('No one')}',
          '''Three
          lines''', '${a} ${b}');
      """;
      final texts = [for (final (_, text) in _literalsIn(code)) text];
      expect(texts, [
        ...['Vote', "Can't vote", r'\d', 'key', 'two words', '· votes', 'No one', 'by ·'],
        ...['Three\n          lines', '· ·'],
      ]);
      expect(texts.where(_forPeople.hasMatch), hasLength(7));
    });
  });

  test('in Malay, accounts are suspended and not people: that would be to hang them', () {
    const texts = MalayAppTexts();
    final all = [
      ...[texts.suspend, texts.suspendQuestion('Farid'), texts.suspendedBecause('Iklan')],
      ...[texts.suspendedPeople, texts.nobodySuspended, texts.cantSuspendStaff],
      texts.suspended('Iklan', null),
      for (final (title: _, :text) in texts.rulesText)
        for (final part in text) ...part.split('. ').where((one) => one.contains('gantung')),
    ];
    expect(all, hasLength(9));
    for (final text in all) {
      expect(text.toLowerCase(), contains('akaun'));
    }
  });

  for (final locale in AppTexts.locales) {
    testWidgets('the titles are not cut off on a small phone with big letters: $locale', (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = [locale];
      final app = await Harness.start(
        tester,
        name: 'Siti',
        role: Role.admin,
        size: const Size(360, 640),
        textScale: 2,
      );
      final ben = await (await app.server.join('Ben')).me();
      for (final page in [
        const RulesScreen(),
        const BlockedScreen(),
        const DeleteAccountScreen(),
        const FlaggedScreen(),
        const SuspendedScreen(),
        PersonScreen(ben.id),
        const NoticesScreen(),
        const ReportFormScreen(),
        const EditProfileScreen(),
      ]) {
        await app.openPage(page);
        final title = find.descendant(
          of: find.descendant(of: find.byType(AppBar), matching: find.byType(NavigationToolbar)),
          matching: find.byWidgetPredicate((widget) => widget is Text && widget.data!.length > 1),
        );
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: title, matching: find.byType(RichText)),
        );
        expect(paragraph.didExceedMaxLines, isFalse, reason: tester.widget<Text>(title).data);
        Navigator.pop(tester.element(find.byType(AppBar)));
        await app.settle();
      }
    });
  }

  group('in Malay:', () {
    _inMalay('before the login', (app) async {
      _expectMalay(app);
      await app.tap('Log masuk');
      expect(find.text('Sila masukkan kata laluan anda'), findsOneWidget);
      _expectMalay(app);
      await app.tap('Lupa kata laluan?');
      _expectMalay(app);
      await app.tap('OK');
      await app.tap('Daftar');
      await app.tap(find.widgetWithText(FilledButton, 'Daftar'));
      expect(find.text('Sila masukkan nama anda'), findsOneWidget);
      _expectMalay(app);
    });

    _inMalay('the tabs without a report', name: 'Siti', (app) async {
      for (final tab in ['Utama', 'Laporan', 'Peta', 'Profil']) {
        await app.tap(_tab(tab));
        _expectMalay(app);
      }
    });

    _inMalay('the tabs with reports', name: 'Siti', role: Role.moderator, (app) async {
      for (final status in ReportStatus.known) {
        addReport(app.server, description: 'Lubang di jalan', status: status);
      }
      await app.open();
      _expectMalay(app);
      final periods = find.byType(SegmentedButton<TrendPeriod>);
      await app.tap(find.descendant(of: periods, matching: find.byType(TextButton)).last);
      _expectMalay(app);
      await app.tap(_tab('Laporan'));
      _expectMalay(app);
      await app.tap(find.byTooltip('Isih'));
      _expectMalay(app);
      await app.tap(find.byType(CheckedPopupMenuItem<ReportSort>).last);
      await app.tap(_tab('Peta'));
      _expectMalay(app);
      await app.tap(find.widgetWithText(FilterChip, 'Selesai'));
      // Where they all are.
      await app.tap(find.bySemanticsLabel('3 laporan'));
      _expectMalay(app);
      Navigator.pop(app.tester.element(find.byType(BottomSheet)));
      await app.settle();
      await app.tap(_tab('Profil'));
      _expectMalay(app);
      app.goOffline();
      await app.tap('Log keluar');
      _expectMalay(app);
    });

    _inMalay('a report', name: 'Siti', role: Role.admin, (app) async {
      final id = addReport(
        app.server,
        description: 'Lubang di jalan',
        status: ReportStatus.resolved,
        at: DateTime(2025, 8, 5, 9, 30),
        resolvedAt: DateTime(2025, 12, 6, 14, 5),
      );
      await app.session.client.addComment(id, 'Terima kasih');
      await app.openPage(ReportScreen(id: id));
      // Material has loaded the names of the months.
      expect(find.text('5 Ogo 2025, 09:30'), findsOneWidget);
      expect(find.text('Selesai pada 6 Dis 2025, 14:05'), findsOneWidget);
      _expectMalay(app);
      await app.tap('Tukar status');
      _expectMalay(app);
      await app.tap(find.widgetWithText(MenuItemButton, 'Dalam tindakan'));
      _expectMalay(app);
      await app.tap('Simpan');
      expect(find.byTooltip('Kembali'), findsOneWidget);
      await app.tap(find.byTooltip('Padam laporan ini'));
      _expectMalay(app);
      await app.tap('Padam');
      expect(find.text('Laporan sudah dipadam'), findsOneWidget);
      _expectMalay(app);
    });

    _inMalay('a new report', name: 'Siti', device: FakeDevice()..place = null, (app) async {
      await app.openPage(const ReportFormScreen());
      await app.tap('Hantar laporan');
      expect(find.text('Sila terangkan masalah itu'), findsOneWidget);
      _expectMalay(app);
      await app.type('Apakah masalahnya?', 'Lampu jalan rosak');
      await app.tap(find.byTooltip('Kembali'));
      _expectMalay(app);
    });

    _inMalay('a report that waits', name: 'Siti', (app) async {
      await app.openPage(const ReportFormScreen());
      _expectMalay(app);
      await app.type('Apakah masalahnya?', 'Lampu jalan rosak');
      app.goOffline();
      await app.tap('Hantar laporan');
      _expectMalay(app);
      // The message goes.
      await app.tester.pump(const Duration(seconds: 5));
      await app.tap(_tab('Profil'));
      await app.tap('Log keluar');
      _expectMalay(app);
      Navigator.pop(app.tester.element(find.byType(AlertDialog)));
      await app.settle();
      await app.scrollTo(find.text('Lampu jalan rosak'));
      await app.tap(find.byIcon(Icons.delete_outline));
      _expectMalay(app);
    });

    _inMalay('a photo and a place', name: 'Siti', (app) async {
      final report = await app.session.client.reportProblem('Lubang di jalan', photo: onePixel);
      await app.openPage(ReportScreen(id: report.id));
      await app.tap(find.bySemanticsLabel('Buka foto'));
      _expectMalay(app);
      await app.tap(find.byTooltip('Kembali'));
      await app.tap(find.byType(SmallMap));
      _expectMalay(app);
    });

    _inMalay('notices', name: 'Siti', (app) async {
      await app.openPage(const NoticesScreen());
      _expectMalay(app);
      final report = await app.session.client.reportProblem('Lubang di jalan');
      final staff = await app.server.join('Farid', role: Role.moderator);
      await staff.setStatus(report.id, ReportStatus.inProgress);
      await staff.addComment(report.id, 'Terima kasih');
      final other = await app.session.client.reportProblem('Jam tangan murah');
      final comment = await app.session.client.addComment(report.id, 'Telefon saya');
      await staff.removeComment(comment.id, reason: 'Iklan');
      await staff.removeReport(other.id, reason: 'Iklan');
      await app.pull();
      expect(find.text('Kakitangan: Iklan'), findsNWidgets(2));
      _expectMalay(app);
      await app.scrollTo(find.text('Status laporan anda sekarang: Dalam tindakan'));
      expect(find.text('Farid memberikan komen pada laporan anda:'), findsOneWidget);
      _expectMalay(app);
    });

    _inMalay('the profile and the password', name: 'Siti', (app) async {
      await app.openPage(const EditProfileScreen());
      _expectMalay(app);
      await app.tap('Tukar kata laluan');
      await app.type('Kata laluan semasa', 'salah');
      await app.type('Kata laluan baharu', 'pendek');
      await app.tap(find.widgetWithText(FilledButton, 'Tukar kata laluan'));
      _expectMalay(app);
    });

    _inMalay('the rules', (app) async {
      await app.openPage(const RulesScreen());
      expect(find.text('Apa yang sesuai di sini'), findsOneWidget);
      _expectMalay(app);
    });

    _inMalay('what one can do about others', name: 'Siti', (app) async {
      final eve = await app.server.join('Eve');
      final report = await eve.reportProblem('Lubang di jalan');
      final staff = await app.server.join('Farid', role: Role.moderator);
      await staff.addComment(report.id, 'Terima kasih');
      await app.openPage(ReportScreen(id: report.id));
      await app.scrollTo(find.text('Kakitangan'));
      await app.tap(find.byTooltip('Lagi tentang komen Farid'));
      _expectMalay(app);
      await app.tap('Adukan kandungan ini');
      await app.tap('Sebab lain');
      await app.tap(find.widgetWithText(FilledButton, 'Hantar'));
      expect(find.text('Sila nyatakan sebabnya'), findsOneWidget);
      _expectMalay(app);
      await app.type('Keterangan', 'Gurauan');
      await app.tap(find.widgetWithText(FilledButton, 'Hantar'));
      expect(find.textContaining('Terima kasih. Kakitangan'), findsOneWidget);
      _expectMalay(app);
      // That of the report. Staff can't be blocked.
      await app.tap(find.byTooltip('Lagi'));
      await app.tap('Sekat Eve');
      _expectMalay(app);
      await app.tap(find.widgetWithText(FilledButton, 'Sekat'));
      _expectMalay(app);
      await app.openPage(const BlockedScreen());
      _expectMalay(app);
      expect(find.bySemanticsLabel('Nyahsekat Eve'), findsOneWidget);
      await app.tap('Nyahsekat');
      _expectMalay(app);
    });

    _inMalay('a vote for oneself, and the end of the account', name: 'Siti', (app) async {
      final report = await app.session.client.reportProblem('Lubang di jalan');
      await app.openPage(ReportScreen(id: report.id));
      await app.tap('0 undi');
      expect(find.byType(SnackBar), findsOneWidget);
      _expectMalay(app);
      await app.openPage(const DeleteAccountScreen());
      await app.tester.pump(const Duration(seconds: 5));
      await app.settle();
      await app.tap(find.byType(FilledButton));
      _expectMalay(app);
      await app.type('Kata laluan', 'password of Siti');
      await app.tap(find.byType(FilledButton));
      expect(find.textContaining('Akaun anda sudah dipadam'), findsOneWidget);
      _expectMalay(app);
    });

    _inMalay('what people report to staff', name: 'Siti', role: Role.moderator, (app) async {
      await app.openPage(const FlaggedScreen());
      expect(find.textContaining('Tiada yang perlu disemak'), findsOneWidget);
      _expectMalay(app);
      final farid = await app.server.join('Farid');
      final report = await farid.reportProblem('Jam tangan murah');
      final comment = await farid.addComment(report.id, 'Telefon saya');
      final mei = await app.server.join('Mei');
      await mei.flag(report.id, comment: comment.id, reason: FlagReason.spam);
      for (final reason in FlagReason.values) {
        await (await app.server.join('Kamal${reason.index}'))
            .flag(report.id, reason: reason, note: 'Iklan');
      }
      await app.pull();
      _expectMalay(app);
      await app.tap(find.text('Tiada masalah').first);
      _expectMalay(app);
      await app.tap('Batal');
      await app.tap(find.text('Padam').first);
      await app.tap(find.widgetWithText(FilledButton, 'Padam'));
      expect(find.text('Sila nyatakan sebabnya'), findsOneWidget);
      _expectMalay(app);
      await app.type('Sebab', 'Iklan');
      app.goOffline();
      await app.tap(find.widgetWithText(FilledButton, 'Padam'));
      _expectMalay(app);
      app.goOnline();
      await app.tap(find.widgetWithText(FilledButton, 'Padam'));
      expect(find.byType(AlertDialog), findsNothing);
      await app.tap(find.byTooltip('Kembali'));
      await app.tap(_tab('Profil'));
      _expectMalay(app);
    });

    _inMalay('a person', name: 'Siti', role: Role.admin, (app) async {
      await app.openPage(const SuspendedScreen());
      _expectMalay(app);
      await app.tap(find.byTooltip('Kembali'));
      final report = await (await app.server.join('Farid')).reportProblem('Jam tangan murah');
      final mei = await app.server.join('Mei', role: Role.moderator);
      await mei.setStatus(report.id, ReportStatus.rejected, note: 'Iklan');
      await app.openPage(ReportScreen(id: report.id));
      expect(find.textContaining('Ditolak · '), findsOneWidget);
      expect(find.textContaining('oleh Mei'), findsOneWidget);
      _expectMalay(app);
      await app.tap('Farid');
      _expectMalay(app);
      await app.tap('Gantung akaun');
      _expectMalay(app);
      await app.type('Sebab', 'Iklan');
      await app.tap(find.widgetWithText(FilledButton, 'Gantung akaun').last);
      expect(find.text('Akaun digantung: Iklan'), findsOneWidget);
      _expectMalay(app);
      await app.openPage(PersonScreen((await mei.me()).id));
      _expectMalay(app);
    });

    _inMalay('a map with nothing on it', name: 'Siti', (app) async {
      await app.tap(_tab('Peta'));
      await app.tester.pump(const Duration(milliseconds: 400));
      await app.settle();
      expect(
        find.text('Tiada laporan di sini dengan status “Menunggu” atau “Dalam tindakan”.'),
        findsOneWidget,
      );
      _expectMalay(app);
      await app.tap(find.widgetWithText(FilterChip, 'Selesai'));
      expect(find.text('Tiada laporan di sini.'), findsOneWidget);
      _expectMalay(app);
    });

    _inMalay('the link of a report', name: 'Siti', (app) async {
      final report = await app.session.client.reportProblem('Lubang di jalan');
      final messenger = app.tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await app.openPage(ReportScreen(id: report.id));
      await app.tap(find.byTooltip('Salin pautan'));
      expect(find.text('Pautan sudah disalin'), findsOneWidget);
      _expectMalay(app);
    });

    _inMalay('an old app', name: 'Siti', device: FakeDevice()..loadNewVersion = () {}, (app) async {
      const old = MismatchException(appIsOlder: true);
      await app.openPage(
        const Scaffold(
          body: Column(
            children: [
              ProblemLine(old, onRetry: null),
              Expanded(child: Problem(old, onRetry: null)),
            ],
          ),
        ),
      );
      expect(find.widgetWithText(FilledButton, 'Muatkan versi baharu'), findsOneWidget);
      _expectMalay(app);
    });
  });

  group('the language', () {
    Future<Harness> start(WidgetTester tester, List<Locale> phone, {String? name}) {
      tester.platformDispatcher.localesTestValue = phone;
      return Harness.start(tester, name: name);
    }

    testWidgets('is that of the phone', (tester) async {
      final app = await start(tester, const [Locale('ms', 'MY'), Locale('en')]);
      expect(find.text('Log masuk'), findsOneWidget);
      expect(app.session.client.language, 'ms');
      tester.platformDispatcher.localesTestValue = const [Locale('en', 'GB')];
      await tester.pumpAndSettle();
      expect(find.text('Log in'), findsOneWidget);
      expect(app.session.client.language, 'en');
    });

    testWidgets('is the next one that the phone knows, or English', (tester) async {
      await start(tester, const [Locale('fr'), Locale('ms')]);
      expect(find.text('Log masuk'), findsOneWidget);
      tester.platformDispatcher.localesTestValue = const [Locale('fr'), Locale('de')];
      await tester.pumpAndSettle();
      expect(find.text('Log in'), findsOneWidget);
    });

    testWidgets('can be chosen before the login, and is kept', (tester) async {
      final app = await start(tester, const [Locale('en', 'US')]);
      expect(find.text('English'), findsNothing);
      await app.tap('Bahasa Melayu');
      expect(find.text('Log masuk'), findsOneWidget);
      await app.open();
      await app.tap('English');
      expect(find.text('Log in'), findsOneWidget);
    });

    testWidgets('can be chosen in the profile', (tester) async {
      final app = await start(tester, const [Locale('en', 'US')], name: 'Ann');
      await app.tap('Profile');
      await app.tap('Bahasa Melayu');
      expect(_tab('Profil'), findsOneWidget);
      await app.open();
      await app.tap(_tab('Profil'));
      expect(find.text('Log keluar'), findsOneWidget);
      await app.tap(find.text('Sistem').last);
      expect(find.text('Log out'), findsOneWidget);
      expect(app.read<Settings>().language, isNull);
    });

    testWidgets('is that of the server too', (tester) async {
      final app = await start(tester, const [Locale('en', 'US')]);
      Future<void> login() async {
        await app.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
      }

      await app.tap('Bahasa Melayu');
      await tester.enterText(find.byType(TextFormField).first, 'ann@example.org');
      await tester.enterText(find.byType(TextFormField).last, 'wrong');
      await login();
      expect(find.text('E-mel atau kata laluan salah'), findsOneWidget);
      await app.tap('English');
      await login();
      expect(find.text('The email or password is wrong'), findsOneWidget);
    });

    testWidgets('of a session that ended is that of the app', (tester) async {
      final app = await start(tester, const [Locale('ms')], name: 'Ann');
      app.server.db.execute('DELETE FROM sessions');
      await app.session.refresh();
      await app.settle();
      expect(find.text('Sila log masuk semula'), findsOneWidget);
    });
  });
}

/// Runs a test on a small phone that is in Malay, with small and with large letters. What does not
/// fit fails by itself.
void _inMalay(
  String what,
  Future<void> Function(Harness app) body, {
  String? name,
  Role role = Role.user,
  FakeDevice? device,
}) {
  for (final scale in [1.0, 2.0]) {
    testWidgets('$what, letters ×${scale.round()}', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('ms', 'MY')];
      const size = Size(360, 640);
      await body(
        await Harness.start(
          tester,
          name: name,
          role: role,
          size: size,
          textScale: scale,
          device: device,
        ),
      );
    });
  }
}

/// Of the bar at the bottom.
Finder _tab(String name) => find.widgetWithText(NavigationDestination, name);

/// Words that nearly every English text has one of, and no Malay one.
final _english = RegExp(
  r'\b(the|this|your?|my|it|is|are|be|not|no|and|or|of|to|in|on|for|with|by|at|please|report\w*|'
  r'comment\w*|votes?|photo|place|password|name|new|last|days?|ago)\b',
  caseSensitive: false,
);

/// Nothing on the page, or for a screen reader, is in English.
void _expectMalay(Harness app) {
  final texts = <String?>[
    for (final Element(:widget) in app.tester.allElements)
      ...switch (widget) {
        RichText(:final text) => [text.toPlainText()],
        Tooltip(:final message) => [message],
        Semantics(:final properties) => [properties.label, properties.hint, properties.value],
        _ => const [],
      },
  ];
  expect(texts.nonNulls.where(_english.hasMatch).toSet(), isEmpty);
}

/// The texts between quotes in Dart code and the lines where they end. A dot stands for what is put
/// into them.
List<(int, String)> _literalsIn(String code) {
  final found = <(int, String)>[];
  var at = 0;

  late void Function() readString;

  /// Goes on after the brace that closes the code, or to the end.
  void readCode() {
    for (var open = 0; at < code.length; at++) {
      if (code.startsWith('//', at)) at = code.indexOf('\n', at);
      switch (code[at]) {
        case "'" || '"':
          readString();
        case '{':
          open++;
        case '}' when open-- == 0:
          return;
      }
    }
  }

  readString = () {
    final isRaw = at > 0 && code[at - 1] == 'r';
    final quote = code.startsWith(code[at] * 3, at) ? code[at] * 3 : code[at];
    final text = StringBuffer();
    at += quote.length;
    while (!code.startsWith(quote, at)) {
      if (!isRaw && code[at] == r'$') {
        text.write('·');
        at++;
        if (code[at] == '{') {
          at++;
          readCode();
          at++;
        } else {
          at = code.indexOf(RegExp(r'\W'), at);
        }
      } else {
        if (!isRaw && code[at] == r'\') at++;
        text.write(code[at++]);
      }
    }
    // The last quote is where the caller goes on.
    at += quote.length - 1;
    found.add(('\n'.allMatches(code.substring(0, at)).length + 1, '$text'));
  };

  readCode();
  return found;
}
