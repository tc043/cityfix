import 'package:cityfix/theme.dart';
import 'package:cityfix/widgets/avatar.dart';
import 'package:cityfix/widgets/messages.dart';
import 'package:cityfix/widgets/problem.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

/// How well a text can be read, as WCAG counts it. 4.5 is enough.
double contrast(Color a, Color b) {
  final (one, two) = (a.computeLuminance() + 0.05, b.computeLuminance() + 0.05);
  return one > two ? one / two : two / one;
}

void main() {
  test('describes a time', () {
    final now = DateTime(2026, 3, 1, 12);
    String past(Duration past) => describeTime(now.subtract(past), now: now);
    const second = Duration(seconds: 1);
    expect(past(Duration.zero), 'just now');
    expect(past(const Duration(minutes: 1) - second), 'just now');
    expect(past(const Duration(minutes: 1)), '1 min ago');
    expect(past(const Duration(hours: 1) - second), '59 min ago');
    expect(past(const Duration(hours: 1)), '1 h ago');
    expect(past(const Duration(days: 1) - second), '23 h ago');
    expect(past(const Duration(days: 1)), '28 Feb 2026, 12:00');
    expect(describeTime(DateTime(2025, 12, 31, 23, 59), now: now), '31 Dec 2025, 23:59');
    expect(describeTime(DateTime(2025, 12, 31, 23, 59).toUtc(), now: now), '31 Dec 2025, 23:59');
    // The clock of the phone is behind.
    expect(past(const Duration(minutes: -3)), 'just now');
    expect(past(const Duration(days: -2)), '3 Mar 2026, 12:00');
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
