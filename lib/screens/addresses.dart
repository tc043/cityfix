import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'report_screen.dart';
import 'rules_screen.dart';

/// The pages that people may also see without being logged in, by their address.
final publicPages = <String, WidgetBuilder>{RulesScreen.address: (_) => const RulesScreen()};

final _report = RegExp(r'^/report/([A-Za-z0-9_-]+)$');

/// The page at an address, or null if there is none or it is that of a tab.
Route<void>? pageAt(String? address) {
  if (publicPages[address] case final page?) {
    return MaterialPageRoute(
      settings: RouteSettings(name: address),
      builder: page,
    );
  }
  final report = _report.firstMatch(address ?? '');
  return report == null ? null : ReportScreen.route(report[1]!);
}

/// The same address if it leads to a page of the app, or else that of its first tab.
String knownAddress(String address) =>
    HomeScreen.tabAt(address) != null || pageAt(address) != null ? address : HomeScreen.address;
