import 'package:cityfix/screens/home_screen.dart';
import 'package:cityfix/screens/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';

void main() {
  testWidgets('starts with the login', (tester) async {
    await Harness.start(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('starts without a network when logged in', (tester) async {
    await Harness.start(tester, name: 'Ann', offline: true);
    expect(find.byType(HomeScreen), findsOneWidget);
  });
}
