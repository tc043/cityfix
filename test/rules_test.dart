import 'package:cityfix/screens/home_screen.dart';
import 'package:cityfix/screens/login_screen.dart';
import 'package:cityfix/screens/register_screen.dart';
import 'package:cityfix/screens/rules_screen.dart';
import 'package:cityfix/texts/english.dart';
import 'package:cityfix/texts/malay.dart';
import 'package:cityfix/texts/texts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/contrast.dart';
import 'support/harness.dart';
import 'support/reports.dart';
import 'support/sizes.dart';

void main() {
  // A tap that hits nothing would make a test pass that should not.
  setUpAll(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDownAll(() => WidgetController.hitTestWarningShouldBeFatal = false);

  group('The rules', () {
    testAllSizes('fit', (tester, size, theme) async {
      final server = TestServer(contact: 'City council, help@cityfix.example.org ' * 3);
      final app = await Harness.start(tester, server: server, size: size, theme: theme);
      await app.openPage(const RulesScreen());
      expectReadable(tester);
      await tester.ensureVisible(find.textContaining('help@cityfix.example.org'));
      await app.settle();
      expect(find.textContaining('help@cityfix.example.org').hitTestable(), findsOneWidget);
      expectReadable(tester);
    });

    testWidgets('can be read before the login', (tester) async {
      final app = await Harness.start(tester);
      await app.tap('Rules and privacy');
      expect(find.byType(RulesScreen), findsOneWidget);
      await tester.pageBack();
      await app.settle();
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('can be read while registering, and nothing typed is lost', (tester) async {
      final app = await Harness.start(tester);
      await app.tap('Register');
      await app.type('Name', 'Ann Lee');
      expect(find.text('By registering, you accept the rules.'), findsOneWidget);
      await app.tap('Rules and privacy');
      expect(find.byType(RulesScreen), findsOneWidget);
      await tester.pageBack();
      await app.settle();
      expect(find.byType(RegisterScreen), findsOneWidget);
      expect(find.text('Ann Lee'), findsOneWidget);
    });

    testWidgets('are in the profile', (tester) async {
      final app = await Harness.start(tester, name: 'Ann');
      await app.tap('Profile');
      await app.tap('Rules and privacy');
      expect(find.byType(RulesScreen), findsOneWidget);
      expect(find.byType(HomeScreen, skipOffstage: false), findsOneWidget);
    });

    testWidgets('say whom to ask, as far as the server knows', (tester) async {
      final app = await Harness.start(tester);
      await app.openPage(const RulesScreen());
      expect(find.textContaining('whoever gave you the address of this server'), findsOneWidget);
      expect(find.byType(SelectableText), findsNothing);
    });

    testWidgets('can be read without a network, and ask again for the contact', (tester) async {
      final server = TestServer(contact: 'help@cityfix.example.org');
      final app = await Harness.start(tester, server: server, offline: true);
      await app.openPage(const RulesScreen());
      expect(find.text('What belongs here'), findsOneWidget);
      expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
      app.goOnline();
      await app.tap('Try again');
      expect(find.text('help@cityfix.example.org'), findsOneWidget);
      expect(find.bySemanticsLabel('help@cityfix.example.org'), findsOneWidget);
      expect(find.textContaining("Can't reach CityFix"), findsNothing);
    });

    test('say the same in both languages', () {
      List<int> shape(List<({String title, List<String> text})> parts) => [
        for (final part in parts) part.text.length,
      ];
      const english = EnglishAppTexts(), malay = MalayAppTexts();
      expect(shape(malay.rulesText), shape(english.rulesText));
      // They name what the buttons are called.
      for (final texts in <AppTexts>[english, malay]) {
        final all = [for (final part in texts.rulesText) ...part.text].join('\n');
        for (final name in [texts.reportToStaff, texts.deleteAccount, texts.staff]) {
          expect(all, contains('“$name”'));
        }
      }
    });
  });
}
