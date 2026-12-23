import 'package:cityfix/data/outbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

/// The screens that everything has to fit on, with letters of twice the size on some.
const screens = [
  (size: Size(360, 640), text: 1.0, theme: ThemeMode.light),
  (size: Size(360, 640), text: 2.0, theme: ThemeMode.dark),
  (size: Size(640, 360), text: 1.0, theme: ThemeMode.dark),
  (size: Size(640, 360), text: 2.0, theme: ThemeMode.light),
  (size: Size(1280, 800), text: 1.0, theme: ThemeMode.light),
];

final longName = 'Maximiliana Konstantinopolitanopoulou ' * 2;
final longText = 'There is a very deep hole in the road, right behind the crossing. ' * 25;

extension Reporting on CityFixClient {
  Future<Report> reportProblem(
    String description, {
    DateTime? at,
    String? address,
    List<int>? photo,
    double latitude = 3.139,
    double longitude = 101.6869,
  }) => send(
    NewReport(
      id: Outbox.newId(),
      description: description,
      latitude: latitude,
      longitude: longitude,
      address: address,
      createdAt: at ?? DateTime.now(),
      photo: photo,
    ),
  );
}

extension Looking on Harness {
  /// Opens a page above the others.
  Future<void> show(Widget page) async {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    await settle();
  }

  /// Makes all letters larger, as the user can in the settings of the phone.
  void enlargeText(double factor) {
    tester.platformDispatcher.textScaleFactorTestValue = factor;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  /// Scrolls down the page or list that can be seen until [what] shows up.
  Future<void> scrollTo(Finder what) async {
    for (var i = 0; i < 200 && what.evaluate().isEmpty; i++) {
      await tester.drag(_page, const Offset(0, -200));
      await settle();
    }
    await tester.ensureVisible(what.first);
    await settle();
  }

  /// Goes to the top and pulls.
  Future<void> pull() async {
    tester.state<ScrollableState>(_page).position.jumpTo(0);
    await settle();
    await tester.fling(_page, const Offset(0, 400), 1200);
    await settle();
  }

  /// The innermost of what scrolls up and down, but not the lines of a text field.
  Finder get _page => find
      .byWidgetPredicate(
        (widget) =>
            widget is Scrollable &&
            widget.axisDirection == AxisDirection.down &&
            widget.physics is AlwaysScrollableScrollPhysics,
      )
      .last;
}
