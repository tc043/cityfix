// The whole app on a real device, with a real server at the address that the app knows by itself: port
// 8080 of this computer.
//
//     flutter test integration_test -d linux
//
// tool/phone.dart runs it on an Android emulator. There it goes on: the server stops, and a report is
// written without it. What this prints tells that program what to do, and when.
import 'package:cityfix/data/session.dart';
import 'package:cityfix/main.dart' as app;
import 'package:cityfix/widgets/status_mark.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether somebody stops the server when this asks for it.
const _serverStops = bool.fromEnvironment('SERVER_STOPS');

const _password = 'only for this check';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  WidgetController.hitTestWarningShouldBeFatal = true;

  testWidgets('registers, reports a problem, finds it again and logs out', (tester) async {
    // Another one each time, since the server may know the last one.
    final email = 'ann${DateTime.now().millisecondsSinceEpoch}@example.org';
    // Or a run that stopped half way is still logged in.
    await (await SharedPreferences.getInstance()).clear();
    await app.main();

    await tester.touch('Register');
    await tester.type('Name', 'Ann');
    await tester.type('Email', email);
    await tester.type('Password', _password);
    await tester.type('Repeat password', _password);
    await tester.touch(find.widgetWithText(FilledButton, 'Register'));
    await tester.see('Report a problem');
    await tester.show('home');

    await tester.touch('Report a problem');
    await tester.type('What is the problem?', 'Pothole at the gate');
    await tester.choosePlace();
    await tester.show('form');
    await tester.touch('Send report');
    await tester.see('Reported. Thank you!');

    await tester.touch(_tab('Reports'));
    await tester.see('Pothole at the gate');
    await tester.show('list');

    await tester.touch(_tab('Map'));
    final pin = find.descendant(
      of: find.byType(MarkerLayer),
      matching: find.ancestor(of: find.byType(StatusMark), matching: find.byType(InkWell)),
    );
    await tester.see(pin);
    await tester.show('map');
    await tester.touch(pin);
    await tester.touch('Open report');
    await tester.see(find.widgetWithText(AppBar, 'Report'));
    await tester.see('Pothole at the gate');
    await tester.show('report');
    await tester.touch(find.byTooltip('Back'));

    await tester.touch(_tab('Profile'));
    await tester.touch('Log out');
    await tester.touch(find.descendant(of: find.byType(Dialog), matching: find.text('Log out')));
    await tester.see('Log in');
    if (!_serverStops) return;

    await tester.type('Email', email);
    await tester.type('Password', _password);
    await tester.touch('Log in');
    await tester.touch('Report a problem');
    await tester.type('What is the problem?', 'Written without the server');
    await tester.choosePlace();
    debugPrint('Now: stop the server');
    await tester.until('the server stops', () async => !await _answers());
    await tester.touch('Send report');
    await tester.see(find.textContaining('CityFix keeps it and sends it later'));
    await tester.show('waiting');
    debugPrint('Now: close the app');
    await tester.until('somebody closes the app', () async => false);
  }, timeout: const Timeout(Duration(minutes: 10)));
}

/// At the bottom of a phone, and on the left of a wide screen.
Finder _tab(String name) => find.descendant(
  of: find.byWidgetPredicate((widget) => widget is NavigationBar || widget is NavigationRail),
  matching: find.text(name),
);

Future<bool> _answers() async {
  try {
    await http
        .get(Session.defaultServer.resolve('/api/health'))
        .timeout(const Duration(seconds: 2));
    return true;
  } on Exception {
    return false;
  }
}

extension on WidgetTester {
  /// Waits for something, as a user does: a new emulator is slow.
  Future<void> until(String what, Future<bool> Function() isSo) async {
    final end = DateTime.now().add(const Duration(minutes: 1));
    while (!await isSo()) {
      if (DateTime.now().isAfter(end)) {
        final texts = widgetList<Text>(find.byType(Text)).map((text) => text.data ?? '');
        fail('It took too long until $what. On the screen:\n${texts.join('\n')}');
      }
      await pump(const Duration(milliseconds: 100));
    }
  }

  /// [what] is a text or a [Finder].
  Future<void> see(Object what) =>
      until('there was: $what', () async => _find(what).evaluate().isNotEmpty);

  Future<void> touch(Object what) async {
    await see(what);
    // It can still move away: the keyboard comes, or an address arrives above it.
    await until('one can touch: $what', () async {
      await ensureVisible(_find(what).first);
      await _rest();
      return _find(what).first.hitTestable().evaluate().isNotEmpty;
    });
    await tap(_find(what).first);
    await _rest();
  }

  Future<void> type(String label, String text) async {
    final field = find.widgetWithText(TextFormField, label);
    await see(field);
    await ensureVisible(field);
    await enterText(field, text);
    await _rest();
  }

  /// A phone knows where it is. Many computers don't.
  Future<void> choosePlace() => defaultTargetPlatform == TargetPlatform.android
      ? see(find.textContaining('This is where you are'))
      : touch('Put the pin in the middle');

  /// Lets a page be seen for long enough to take a picture of it, with its map and no keyboard.
  Future<void> show(String page) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await until('the keyboard is gone', () async => view.viewInsets.bottom == 0);
    await pump(const Duration(seconds: 3));
    debugPrint('Page: $page');
    await pump(const Duration(seconds: 4));
  }

  /// Until pages, menus and the keyboard have moved to their place.
  Future<void> _rest() => pump(const Duration(milliseconds: 700));

  Finder _find(Object what) => what is Finder ? what : find.text(what as String);
}
