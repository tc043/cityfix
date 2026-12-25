import 'package:cityfix/data/device.dart';
import 'package:cityfix/texts/english.dart';
import 'package:cityfix/texts/malay.dart';
import 'package:cityfix/texts/texts.dart';
import 'package:cityfix/theme.dart';
import 'package:cityfix/widgets/avatar.dart';
import 'package:cityfix/widgets/messages.dart';
import 'package:cityfix/widgets/password_field.dart';
import 'package:cityfix/widgets/problem.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'support/harness.dart';

/// How well a text can be read, as WCAG counts it. 4.5 is enough.
double contrast(Color a, Color b) {
  final (one, two) = (a.computeLuminance() + 0.05, b.computeLuminance() + 0.05);
  return one > two ? one / two : two / one;
}

/// A page in Malay, without the app around it.
Widget malay(Widget page) => MaterialApp(
  locale: const Locale('ms'),
  supportedLocales: AppTexts.locales,
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: Scaffold(body: page),
);

void main() {
  setUpAll(loadDates);

  test('describes a time', () {
    const texts = EnglishAppTexts();
    final now = DateTime(2026, 3, 1, 12);
    String past(Duration past) => describeTime(texts, now.subtract(past), now: now);
    const second = Duration(seconds: 1);
    expect(past(Duration.zero), 'just now');
    expect(past(const Duration(minutes: 1) - second), 'just now');
    expect(past(const Duration(minutes: 1)), '1 min ago');
    expect(past(const Duration(hours: 1) - second), '59 min ago');
    expect(past(const Duration(hours: 1)), '1 h ago');
    expect(past(const Duration(days: 1) - second), '23 h ago');
    expect(past(const Duration(days: 1)), '28 Feb 2026, 12:00');
    expect(describeTime(texts, DateTime(2025, 12, 31, 23, 59), now: now), '31 Dec 2025, 23:59');
    expect(
      describeTime(texts, DateTime(2025, 12, 31, 23, 59).toUtc(), now: now),
      '31 Dec 2025, 23:59',
    );
    // The clock of the phone is behind.
    expect(past(const Duration(minutes: -3)), 'just now');
    expect(past(const Duration(days: -2)), '3 Mar 2026, 12:00');
  });

  test('says times and numbers in Malay', () {
    const texts = MalayAppTexts();
    final now = DateTime(2026, 3, 1, 12);
    String past(Duration past) => describeTime(texts, now.subtract(past), now: now);
    expect(past(Duration.zero), 'baru sahaja');
    expect(past(const Duration(minutes: 1)), '1 minit lalu');
    expect(past(const Duration(hours: 23)), '23 jam lalu');
    expect(past(const Duration(days: -2)), '3 Mac 2026, 12:00');
    expect(describeTime(texts, DateTime(2025, 12, 31, 9, 5), now: now), '31 Dis 2025, 09:05');
    // One word for one and for many.
    expect([texts.votes(1), texts.votes(12)], ['1 undian', '12 undian']);
    expect(texts.commentsTitle(3), 'Komen (3)');
    expect(
      texts.noReportsWith(ReportStatus.inProgress),
      'Tiada laporan dengan status “Dalam tindakan”.',
    );
  });

  testWidgets('a problem, a question and a field are in Malay', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      malay(
        ListView(
          children: [
            const Problem(OfflineException(), onRetry: null),
            const ProblemLine(NoPlaceException(NoPlace.off), onRetry: null),
            PasswordField(controller: controller, validator: (_) => null),
          ],
        ),
      ),
    );
    expect(find.text('CityFix tidak dapat dihubungi. Sila semak sambungan anda.'), findsOneWidget);
    expect(
      find.text('Lokasi dimatikan pada peranti ini. Maklumat di sini mungkin bukan yang terkini.'),
      findsOneWidget,
    );
    expect(find.text('Cuba lagi'), findsNWidgets(2));
    expect(find.text('Kata laluan'), findsOneWidget);
    expect(find.byTooltip('Tunjukkan kata laluan'), findsOneWidget);

    confirm(
      tester.element(find.byType(PasswordField)),
      title: 'Padam?',
      text: 'Semua sekali.',
      action: 'Padam',
    ).ignore();
    await tester.pumpAndSettle();
    expect(find.text('Batal'), findsOneWidget);
  });

  testWidgets('an app or a server that is too old is not a network that is gone', (tester) async {
    for (final (error, message) in [
      (const MismatchException(appIsOlder: true), 'This version of CityFix is too old'),
      (const MismatchException(appIsOlder: false), 'This app is newer than the CityFix server'),
      (const ApiException(426, 'Please update'), 'Please update'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            children: [
              Expanded(child: Problem(error, onRetry: () {})),
              ProblemLine(error, onRetry: () {}),
            ],
          ),
        ),
      );
      expect(find.textContaining(message), findsNWidgets(2));
      expect(find.byIcon(Icons.system_update_alt), findsNWidgets(2));
      expect(find.byIcon(Icons.cloud_off), findsNothing);
    }
  });

  testWidgets('in a browser, loading the page again is the update', (tester) async {
    var loaded = 0, tried = 0;
    Future<void> show(Object error, {double textScale = 1}) => tester.pumpWidget(
      Provider<Device>.value(
        value: FakeDevice()..loadNewVersion = () => loaded++,
        child: MaterialApp(
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            child: Scaffold(
              body: Column(
                children: [
                  Expanded(child: Problem(error, onRetry: () => tried++)),
                  ProblemLine(error, onRetry: () => tried++),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final buttons = find.text('Load the new version');
    for (final old in [
      const MismatchException(appIsOlder: true),
      const ApiException(426, 'Please update'),
    ]) {
      await show(old);
      expect(buttons, findsNWidgets(2));
      expect(find.text('Try again'), findsNothing);
    }
    await tester.tap(buttons.first);
    await tester.tap(buttons.last);
    await show(const MismatchException(appIsOlder: true), textScale: 2);
    await tester.tap(find.byTooltip('Load the new version'));
    expect((loaded, tried), (3, 0));

    for (final other in [const MismatchException(appIsOlder: false), const OfflineException()]) {
      await show(other);
      expect(buttons, findsNothing);
      expect(find.text('Try again'), findsNWidgets(2));
    }
    await tester.tap(find.text('Try again').first);
    expect((loaded, tried), (3, 1));
  });

  for (final mode in Brightness.values) {
    Widget page(Widget Function(BuildContext) build) => MaterialApp(
      theme: cityFixTheme(mode),
      home: Scaffold(body: Builder(builder: build)),
    );

    testWidgets('a message can be read: ${mode.name}', (tester) async {
      await tester.pumpWidget(page((_) => const SizedBox.expand()));
      final context = tester.element(find.byType(SizedBox).last);
      for (final isError in [false, true]) {
        showMessage(context, 'Hello', isError: isError);
        await tester.pumpAndSettle();
        final text = tester.renderObject<RenderParagraph>(find.text('Hello')).text.style!.color!;
        final back = tester
            .widget<Material>(
              find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first,
            )
            .color!;
        expect(contrast(text, back), greaterThan(4.5));
      }
    });
  }

  testWidgets('a problem and a question scroll when there is little room', (tester) async {
    tester.view.physicalSize = const Size(320, 200);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    var tries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Problem(const OfflineException(), onRetry: () => tries++)),
      ),
    );
    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    expect(tries, 1);

    bool? answer;
    confirm(
      tester.element(find.byType(Problem)),
      title: 'Remove this report?',
      text: 'It goes away for everyone, with its photo and its comments. ' * 3,
      action: 'Remove',
    ).then((given) => answer = given).ignore();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);
  });

  testWidgets('an avatar without a picture shows the first letter', (tester) async {
    for (final (name, letter) in [('  émile', 'É'), ('👩‍🚒 Fire', '👩‍🚒'), ('', '?')]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Avatar(Person(id: '1', name: name)),
        ),
      );
      expect(find.text(letter), findsOneWidget);
    }
  });

  testWidgets('an avatar whose picture does not load shows it too', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    Navigator.push(
      tester.element(find.byType(NavigationBar)),
      MaterialPageRoute<void>(
        builder: (_) => const Avatar(Person(id: '1', name: 'Zoe', avatar: '/photos/gone')),
      ),
    ).ignore();
    await app.settle();
    expect(find.text('Z'), findsOneWidget);
  });
}
