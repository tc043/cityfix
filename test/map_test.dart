import 'dart:async';
import 'dart:math';

import 'package:cityfix/data/device.dart';
import 'package:cityfix/data/report_events.dart';
import 'package:cityfix/data/settings.dart';
import 'package:cityfix/screens/map_tab.dart';
import 'package:cityfix/screens/report_screen.dart';
import 'package:cityfix/texts/english.dart';
import 'package:cityfix/theme.dart';
import 'package:cityfix/widgets/map_tiles.dart';
import 'package:cityfix/widgets/pin_groups.dart';
import 'package:cityfix/widgets/place.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'support/contrast.dart';
import 'support/harness.dart';
import 'support/real_things.dart';
import 'support/rows.dart';
import 'support/sizes.dart';
import 'support/slow_server.dart';

const kualaLumpur = LatLng(3.139, 101.6869);
const penang = LatLng(5.4141, 100.3288);
const johorBahru = LatLng(1.4927, 103.7414);
const sandakan = LatLng(5.8394, 118.1172);

extension on Harness {
  /// Waits until the map has been still for long enough to ask for its pins.
  Future<void> still() async {
    await settle();
    await tester.pump(const Duration(milliseconds: 400));
    await settle();
  }

  Future<void> openMap() async {
    await tester.tap(find.byIcon(Icons.map));
    await still();
  }

  MapCamera get camera => MapCamera.of(tester.element(find.byType(MapCredit)));
  int get asked => server.requests['GET /api/pins'] ?? 0;
  bool get showsCountry => camera.visibleBounds.containsBounds(
    LatLngBounds.fromPoints(const [penang, johorBahru, sandakan]),
  );

  Future<void> press(LogicalKeyboardKey key, {String? character}) async {
    await tester.sendKeyEvent(key, character: character);
    await still();
  }

  Future<void> drag(Offset by) async {
    // Next to the pins, which are in the middle.
    await tester.dragFrom(tester.getTopLeft(find.byType(FlutterMap)) + const Offset(60, 200), by);
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Finder pin(String label) => find.bySemanticsLabel(label);
Finder filter(String status) => find.widgetWithText(FilterChip, status);

class _Tiles extends TileProvider {
  _Tiles(this.picture);

  final Uint8List picture;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) => MemoryImage(picture);
}

/// What a map shows at some places.
Future<List<Color>> _colorsAt(WidgetTester tester, List<Offset> places) async {
  final colors = await tester.runAsync(() async {
    final image = await captureImage(tester.element(find.byType(FlutterMap)));
    final bytes = (await image.toByteData())!;
    return [
      for (final Offset(:dx, :dy) in places)
        // They come as RGBA.
        Color(bytes.getUint32((dy.round() * image.width + dx.round()) * 4) >> 8 | 0xFF000000),
    ];
  });
  return colors!;
}

void main() {
  testWidgets('starts where the user is, and asks once', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    app.device.place = penang;
    addReport(app.server, latitude: penang.latitude + 0.002, longitude: penang.longitude);
    addReport(app.server);
    await app.openMap();
    expect(app.camera.center.latitude, closeTo(penang.latitude, 0.001));
    expect(app.camera.center.longitude, closeTo(penang.longitude, 0.001));
    expect(find.bySemanticsLabel('You are here'), findsOneWidget);
    expect(pin('Report, Pending'), findsOneWidget, reason: 'the other one is far away');
    expect(app.asked, 1);
  });

  testAllSizes('starts with the whole country if the user is nowhere', (tester, size, theme) async {
    final app = await Harness.start(tester, name: 'Ann', size: size, theme: theme);
    app.device.place = null;
    addReport(app.server, latitude: johorBahru.latitude, longitude: johorBahru.longitude);
    addReport(app.server, latitude: sandakan.latitude, longitude: sandakan.longitude);
    await app.openMap();
    expect(app.showsCountry, isTrue);
    expect(pin('Report, Pending'), findsNWidgets(2));
    expect(find.byType(SnackBar), findsNothing);
    expect(app.asked, 1);
  });

  testWidgets('says that there is nothing', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    addReport(app.server, latitude: penang.latitude, longitude: penang.longitude);
    await app.openMap();
    expect(find.text('Nothing here is pending or in progress.'), findsOneWidget);
    await app.tap(filter('In progress'));
    expect(find.text('Nothing here is pending.'), findsOneWidget);
    await app.tap(filter('In progress'));
    await app.tap(filter('Resolved'));
    expect(find.text('Nothing is reported here.'), findsOneWidget);
  });

  testWidgets('starts with the area of the server if the phone was never found', (tester) async {
    const perak = Area(south: 3.6, west: 100.3, north: 5.9, east: 101.8);
    final server = TestServer(area: perak);
    final app = await Harness.start(tester, name: 'Ann', server: server);
    app.device.place = null;
    addReport(server, latitude: 4.6, longitude: 101.1);
    await app.openMap();
    final view = app.camera.visibleBounds;
    expect(view.contains(LatLng(perak.south, perak.west)), isTrue);
    expect(view.contains(LatLng(perak.north, perak.east)), isTrue);
    expect(view.north - view.south, lessThan(6));
    expect(pin('Report, Pending'), findsOneWidget);
    expect(app.asked, 1);

    // Once it was found, that is the better start, and nobody has to ask.
    app.device.place = penang;
    await app.open();
    await app.openMap();
    server.requests.clear();
    app.device.place = null;
    await app.open();
    await app.openMap();
    expect(app.camera.center, penang);
    expect(server.requests['GET /api/about'], isNull);
  });

  testWidgets('starts with an area across the date line', (tester) async {
    final server = TestServer(area: const Area(south: -21, west: 176, north: -12, east: -178));
    final app = await Harness.start(tester, name: 'Ann', server: server);
    app.device.place = null;
    addReport(server, latitude: -17, longitude: 178);
    addReport(server, latitude: -17, longitude: -179);
    await app.openMap();
    expect(app.camera.center.longitude, closeTo(179, 0.1));
    expect(pin('Report, Pending'), findsNWidgets(2));
  });

  testWidgets('an area that comes late does not pull the map away', (tester) async {
    final server = SlowServer(area: const Area(south: 3.6, west: 100.3, north: 5.9, east: 101.8));
    final app = await Harness.start(tester, name: 'Ann', server: server);
    server.slow.add('/api/about');
    final finding = Completer<void>();
    app.device
      ..place = penang
      ..finding = finding.future;
    await tester.tap(find.byIcon(Icons.map));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await app.drag(const Offset(50, 0));
    final center = app.camera.center;
    server.waiting.single.complete();
    await tester.pump(const Duration(milliseconds: 500));
    expect(app.camera.center, center);
    finding.complete();
    await app.still();

    // Nor away from the user.
    server.waiting.clear();
    app.device.finding = null;
    app.read<Settings>().lastPlace = null;
    await app.open();
    await app.openMap();
    expect(app.camera.center, penang);
    server.waiting.single.complete();
    await app.still();
    expect(app.camera.center, penang);
  });

  testWidgets('goes from the country to the user when the place comes late', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    final finding = Completer<void>();
    app.device
      ..place = penang
      ..finding = finding.future;
    await tester.tap(find.byIcon(Icons.map));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(app.showsCountry, isTrue);
    finding.complete();
    await app.still();
    expect(app.camera.center, penang);
    expect(app.camera.zoom, 15);
  });

  testWidgets('starts where the user was last time', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    app.device.place = penang;
    await app.openMap();
    app.device.place = null;
    await app.open();
    await app.openMap();
    expect(app.camera.center, penang);
  });

  testWidgets('does not pull the map away when the place comes late', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    final finding = Completer<void>();
    app.device
      ..place = penang
      ..finding = finding.future;
    await tester.tap(find.byIcon(Icons.map));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await app.drag(const Offset(50, 0));
    final center = app.camera.center;
    finding.complete();
    await app.still();
    expect(app.camera.center, center);

    // Asked for, it always goes there.
    await app.tap(find.byTooltip('My location'));
    expect(app.camera.center, penang);
  });

  testWidgets('gives up after a while if the phone does not find itself', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    final finding = Completer<void>();
    app.device
      ..place = penang
      ..finding = finding.future;
    await tester.tap(find.byIcon(Icons.map));
    await tester.pump();
    await tester.pump();
    FloatingActionButton button() => tester.widget(
      find.ancestor(of: find.byTooltip('My location'), matching: find.byType(FloatingActionButton)),
    );
    expect(button().onPressed, isNull, reason: 'it is looking');
    await tester.pump(const Duration(seconds: 11));
    await app.settle();
    expect(button().onPressed, isNotNull);
    finding.complete();
    await app.still();
    expect(app.showsCountry, isTrue);
  });

  testWidgets('says why it does not know the place, and opens the settings', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    app.device.place = null;
    await app.openMap();
    Future<void> ask(NoPlace reason) async {
      app.device.reason = reason;
      await app.tap(find.byTooltip('My location'));
      expect(find.text(reason.message(const EnglishAppTexts())), findsOneWidget);
    }

    for (final reason in [NoPlace.off, NoPlace.denied]) {
      await ask(reason);
      await app.tap('Open settings');
      expect(app.device.settingsFor, reason);
      expect(find.byType(SnackBar), findsNothing);
    }
    // It goes away by itself too.
    await ask(NoPlace.denied);
    await tester.pump(const Duration(seconds: 10));
    await app.settle();
    expect(find.byType(SnackBar), findsNothing);

    await ask(NoPlace.notFound);
    expect(find.text('Open settings'), findsNothing);
    app.device.hasSettings = false;
    await tester.pump(const Duration(seconds: 4));
    await app.settle();
    await ask(NoPlace.denied);
    expect(find.text('Open settings'), findsNothing);
  });

  testWidgets('works with the keyboard alone', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    addReport(app.server, latitude: kualaLumpur.latitude + 0.001, description: 'Broken lamp');
    addReport(app.server, latitude: kualaLumpur.latitude + 0.004);
    await app.openMap();
    final node = Focus.of(tester.element(find.byType(MapCredit)));
    for (var i = 0; i < 20 && !node.hasPrimaryFocus; i++) {
      await app.press(LogicalKeyboardKey.tab);
    }
    final frame = find.descendant(
      of: find.byType(MapCredit),
      matching: find.byWidgetPredicate(
        (w) => w is DecoratedBox && (w.decoration as BoxDecoration).border != null,
      ),
    );
    expect(frame, findsOneWidget);
    await app.press(LogicalKeyboardKey.arrowLeft);
    expect(app.camera.center.longitude, lessThan(kualaLumpur.longitude));
    await app.press(LogicalKeyboardKey.minus, character: '-');
    expect(app.camera.zoom, 14);
    await app.press(LogicalKeyboardKey.equal, character: '+');
    expect(app.camera.zoom, 15);

    // From one pin to the next, and into the report.
    final pins = {for (final pin in pin('Report, Pending').evaluate()) pin.widget};
    expect(pins, hasLength(2));
    final seen = <Widget>{};
    for (var i = 0; i < 2; i++) {
      await app.press(LogicalKeyboardKey.tab);
      expect(node.hasFocus && !node.hasPrimaryFocus, isTrue);
      FocusManager.instance.primaryFocus!.context!.visitAncestorElements((above) {
        if (pins.contains(above.widget)) seen.add(above.widget);
        return true;
      });
    }
    expect(seen, pins);
    expect(frame, findsNothing);
    await app.press(LogicalKeyboardKey.enter);
    expect(find.text('Broken lamp'), findsOneWidget);
  });

  testWidgets('has a name and pins for a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await Harness.start(tester, name: 'Ann');
    addReport(app.server);
    addReport(app.server);
    addReport(app.server, latitude: kualaLumpur.latitude + 0.003);
    await app.openMap();
    expect(find.semantics.byLabel('Map\n© OpenStreetMap contributors'), findsOne);
    for (final label in ['Report, Pending', '2 reports']) {
      expect(
        tester.getSemantics(pin(label)),
        isSemantics(label: label, isButton: true, hasTapAction: true, isFocusable: true),
      );
    }
    semantics.dispose();
  });

  testWidgets('asks a moment after the map stops moving, for what is in view', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    app.device.place = kualaLumpur;
    await app.openMap();
    addReport(app.server, latitude: kualaLumpur.latitude + 0.03);
    final before = app.asked;
    for (var i = 0; i < 4; i++) {
      await app.drag(const Offset(0, 180));
      expect(app.asked, before, reason: 'it still moves');
    }
    await app.still();
    expect(app.asked, before + 1);
    expect(pin('Report, Pending'), findsOneWidget);

    // To touch it without moving it asks for nothing.
    await tester.tapAt(tester.getTopLeft(find.byType(FlutterMap)) + const Offset(30, 300));
    await app.still();
    expect(app.asked, before + 1);
  });

  testWidgets('a late answer does not win over a newer one', (tester) async {
    final server = SlowServer();
    final app = await Harness.start(tester, name: 'Ann', server: server);
    await app.openMap();
    server.slow.add('/api/pins');
    Future<void> change() async {
      tester.element(find.byType(MapTab)).read<ReportEvents>().changed();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    await change();
    addReport(server);
    await change();
    expect(server.waiting, hasLength(2));
    server.waiting[1].complete();
    await app.settle();
    expect(pin('Report, Pending'), findsOneWidget);
    server.waiting[0].complete();
    await app.settle();
    expect(pin('Report, Pending'), findsOneWidget);
  });

  testWidgets('a pin shows its status, and opens the report', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    addReport(app.server, latitude: 3.145, description: 'Broken lamp');
    addReport(app.server, latitude: 3.135, status: ReportStatus.inProgress);
    addReport(app.server, latitude: 3.13, status: ReportStatus.resolved);
    addReport(app.server, latitude: 3.142, status: ReportStatus.rejected);
    await app.openMap();
    expect(pin('Report, In progress'), findsOneWidget);
    expect(pin('Report, Resolved'), findsNothing, reason: 'nobody has to do anything there');
    // The filters say what the signs mean.
    for (final name in ['Pending', 'In progress', 'Resolved']) {
      expect(filter(name), findsOneWidget);
    }
    await app.tap(filter('Resolved'));
    expect(pin('Report, Resolved'), findsOneWidget);
    expect(pin('Report, Rejected'), findsNothing);

    await app.tap(pin('Report, Pending'));
    expect(find.text('Broken lamp'), findsOneWidget);
    expect(find.text('Jalan Ampang, Kuala Lumpur'), findsOneWidget);
    await app.tap('Open report');
    expect(find.byType(ReportScreen), findsOneWidget);
    expect(find.text('Open report'), findsNothing);
    await tester.binding.handlePopRoute();
    await app.still();
    expect(find.byType(FlutterMap), findsOneWidget);
  });

  testWidgets('shows the statuses that are on, and one always is', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await Harness.start(tester, name: 'Ann');
    addReport(app.server, latitude: 3.145);
    addReport(app.server, latitude: 3.135, status: ReportStatus.inProgress);
    addReport(app.server, latitude: 3.13, status: ReportStatus.resolved);
    await app.openMap();
    void expectOn(Set<String> on) {
      for (final name in ['Pending', 'In progress', 'Resolved']) {
        expect(tester.getSemantics(filter(name)), isSemantics(isSelected: on.contains(name)));
        expect(pin('Report, $name'), on.contains(name) ? findsOneWidget : findsNothing);
      }
    }

    expectOn({'Pending', 'In progress'});
    expect(app.asked, 1);
    await app.tap(filter('Pending'));
    expectOn({'In progress'});
    expect(app.asked, 2);
    await app.tap(filter('In progress'));
    expectOn({'In progress'});
    expect(app.asked, 2);
    await app.tap(filter('Resolved'));
    await app.tap(filter('In progress'));
    expectOn({'Resolved'});
    // It stays so when the map moves, and when the user comes back to it.
    await app.drag(const Offset(0, 30));
    await app.still();
    await tester.tap(find.byIcon(Icons.home));
    await app.settle();
    await app.openMap();
    expectOn({'Resolved'});
    await app.tap(filter('Pending'));
    await app.tap(filter('In progress'));
    expectOn({'Pending', 'In progress', 'Resolved'});
    semantics.dispose();
  });

  testWidgets('without a network, what is turned off goes at once', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    addReport(app.server, latitude: 3.145);
    addReport(app.server, latitude: 3.135, status: ReportStatus.inProgress);
    await app.openMap();
    app.goOffline();
    await app.tap(filter('Pending'));
    expect(pin('Report, Pending'), findsNothing);
    expect(pin('Report, In progress'), findsOneWidget);
    expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
    await app.tap(filter('Resolved'));
    app.goOnline();
    await app.tap('Try again');
    expect(pin('Report, In progress'), findsOneWidget);
    expect(find.textContaining("Can't reach CityFix"), findsNothing);
  });

  testWidgets('those that are open are there, however many others are newer', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    addReport(app.server, latitude: 3.14, at: DateTime(2026));
    for (var i = 0; i < 1000; i++) {
      addReport(app.server, status: ReportStatus.resolved);
    }
    await app.openMap();
    expect(pin('Report, Pending'), findsOneWidget);
    expect(find.textContaining('newest'), findsNothing);
    await app.tap(filter('Resolved'));
    expect(find.text('These are the newest 1000. Go closer for all.'), findsOneWidget);
  });

  testWidgets('a report that gets resolved leaves the map', (tester) async {
    final app = await Harness.start(tester, name: 'Mo', role: Role.moderator);
    addReport(app.server);
    await app.openMap();
    await app.tap(pin('Report, Pending'));
    await app.tap('Open report');
    final context = tester.element(find.byType(ReportScreen));
    final before = await app.session.client.report(
      tester.widget<ReportScreen>(find.byType(ReportScreen)).id,
    );
    final now = await app.session.client.setStatus(before.id, ReportStatus.resolved);
    context.read<ReportEvents>().changed(now, before);
    await tester.binding.handlePopRoute();
    await app.still();
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Report, ')), findsNothing);
  });

  testWidgets('a pin without an address shows its coordinates', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    addReport(app.server, address: null);
    await app.openMap();
    await app.tap(pin('Report, Pending'));
    expect(find.text('3.13900, 101.68690'), findsOneWidget);
  });

  testWidgets('a pin whose report was removed goes away', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    app.device.place = null;
    addReport(app.server);
    await app.openMap();
    app.server.db.execute('DELETE FROM reports');
    await app.tap(pin('Report, Pending'));
    expect(find.text('Try again'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await app.still();
    expect(pin('Report, Pending'), findsNothing);
  });

  testWidgets('reports at the same place are shown one after the other', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    app.device.place = null;
    for (final name in ['First', 'Second', 'Third']) {
      addReport(app.server, description: name);
    }
    await app.openMap();
    await app.tap(pin('3 reports'));
    expect(find.text('1 of 3 here'), findsOneWidget);
    expect(find.text('First'), findsOneWidget);
    await app.tap(find.byTooltip('The next report'));
    expect(find.text('2 of 3 here'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
    expect(find.text('First'), findsNothing);
    await app.tap(find.byTooltip('The next report'));
    await app.tap(find.byTooltip('The next report'));
    expect(find.text('Third'), findsOneWidget);
  });

  testWidgets('a group comes apart when it is touched', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    app.device.place = null;
    addReport(app.server);
    addReport(app.server, latitude: 3.1393, status: ReportStatus.inProgress);
    await app.openMap();
    await app.tap(pin('2 reports'));
    await app.still();
    expect(pin('Report, Pending'), findsOneWidget);
    expect(pin('Report, In progress'), findsOneWidget);
    expect(find.text('Open report'), findsNothing);
  });

  testWidgets('a thousand pins can still be told apart', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    app.device.place = null;
    final random = Random(1);
    for (var i = 0; i < 1200; i++) {
      addReport(
        app.server,
        latitude: 3.139 + (random.nextDouble() - 0.5) * 0.1,
        longitude: 101.6869 + (random.nextDouble() - 0.5) * 0.1,
      );
    }
    await app.openMap();
    expect(find.textContaining('newest 1000'), findsOneWidget);
    // By touching the largest group again and again, the user gets to a report.
    for (var i = 0; i < 12 && find.text('Open report').evaluate().isEmpty; i++) {
      final middle = tester.getCenter(find.byType(FlutterMap));
      final pins = find.bySemanticsLabel(RegExp(r'^(\d+ reports|Report, .*)$'));
      final centers = [
        for (final pin in pins.evaluate()) tester.getCenter(find.byWidget(pin.widget)),
      ];
      centers.sort((a, b) => (a - middle).distance.compareTo((b - middle).distance));
      await tester.tapAt(centers.first);
      await app.still();
    }
    expect(find.text('Open report'), findsOneWidget);
  });

  testWidgets('without a network it says so, and the map stays', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    app.device.place = null;
    addReport(app.server);
    app.server.offline = true;
    await app.openMap();
    final problem = find.textContaining("Can't reach CityFix");
    final map = tester.getRect(find.byType(FlutterMap));
    expect(tester.getRect(problem).height, lessThan(map.height / 4));
    app.server.offline = false;
    final tiles = tester.state(find.byType(TileLayer));
    await app.tap('Try again');
    expect(problem, findsNothing);
    expect(tester.state(find.byType(TileLayer)), isNot(tiles), reason: 'it loads them again');
    expect(pin('Report, Pending'), findsOneWidget);

    // The pins that are known stay too.
    app.server.offline = true;
    await app.drag(const Offset(20, 20));
    await app.still();
    expect(problem, findsOneWidget);
    expect(pin('Report, Pending'), findsOneWidget);
    app.server.offline = false;
    // It is enough to touch the map.
    await tester.tapAt(tester.getTopLeft(find.byType(FlutterMap)) + const Offset(30, 300));
    await app.still();
    expect(problem, findsNothing);
  });

  testWidgets('loads again when a report changed', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    app.device.place = null;
    final id = addReport(app.server);
    await app.openMap();
    app.server.db.execute("UPDATE reports SET status = 'in_progress' WHERE id = ?", [id]);
    tester.element(find.byType(MapTab)).read<ReportEvents>().changed();
    await app.settle();
    expect(pin('Report, In progress'), findsOneWidget);
  });

  testWidgets('works at the date line', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    app.device.place = const LatLng(-17, 179.999);
    addReport(app.server, latitude: -17, longitude: -179.998);
    addReport(app.server, latitude: -17, longitude: 179.996);
    addReport(app.server, latitude: -17, longitude: 0);
    await app.openMap();
    expect(app.asked, 1);
    expect(pin('Report, Pending'), findsNWidgets(2));
  });

  testAllSizes('fits', (tester, size, theme) async {
    final app = await Harness.start(tester, name: 'Ann', size: size, theme: theme);
    addReport(app.server, description: 'A very long story. ' * 100, address: 'Jalan ' * 50);
    addReport(app.server, description: 'Pneumonoultramicroscopicsilicovolcanoconiosis' * 20);
    await app.openMap();
    await app.tap(pin('2 reports'));
    await app.tap(find.byTooltip('The next report'));
    await app.tap('Open report');
    await tester.binding.handlePopRoute();
    await app.still();
    app.server.offline = true;
    await app.tap(pin('2 reports'));
    expect(find.text('Try again'), findsOneWidget);
    await tester.binding.handlePopRoute();
    tester.element(find.byType(MapTab)).read<ReportEvents>().changed();
    await app.settle();
    expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
    app.device.place = null;
    await app.tap(find.byTooltip('My location'));
    expect(find.text(NoPlace.denied.message(const EnglishAppTexts())), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('a pin can be seen in ${brightness.name} mode, also without the pictures', (
      tester,
    ) async {
      await tester.runAsync(loadFonts);
      final theme = cityFixTheme(brightness);
      for (final picture in [onePixel, Uint8List(1)]) {
        await tester.pumpWidget(
          Provider<TileProvider?>.value(
            key: UniqueKey(),
            value: _Tiles(picture),
            child: MaterialApp(
              theme: theme,
              home: Builder(
                builder: (context) => FlutterMap(
                  options: const MapOptions(initialCenter: penang),
                  children: [
                    const MapTiles(),
                    MarkerLayer(markers: [placePin(context, penang)]),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        // Beside the hole in the pin, and beside the pin.
        final corner = tester.getTopLeft(find.byIcon(Icons.location_pin));
        final [pin, map] = await _colorsAt(tester, [
          corner + const Offset(16, 14),
          corner + const Offset(-20, 14),
        ]);
        expect(contrast(pin, map), greaterThanOrEqualTo(3));
        expect(contrast(map, theme.colorScheme.onSurface), greaterThanOrEqualTo(4.5));
      }
    });
  }

  testWidgets('a small map is one stop for the keyboard, and opens a large one', (tester) async {
    await tester.pumpWidget(
      Provider<TileProvider?>.value(
        value: _Tiles(onePixel),
        child: const MaterialApp(home: Scaffold(body: SmallMap(penang))),
      ),
    );
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(Focus.of(tester.element(find.byType(MapCredit))).hasFocus, isFalse);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Place'), findsOneWidget);
  });

  group('groupPins', () {
    ReportPin at(double latitude, double longitude) => ReportPin(
      id: '$latitude,$longitude',
      latitude: latitude,
      longitude: longitude,
      status: ReportStatus.pending,
    );

    test('keeps every pin, and no two signs cover each other', () {
      final random = Random(2);
      final pins = [
        for (var i = 0; i < 1000; i++)
          at(3 + pow(random.nextDouble(), 3) * 0.2, 101 + pow(random.nextDouble(), 3) * 0.2),
      ];
      for (final zoom in [3, 10, 13, 18]) {
        final groups = groupPins(pins, zoom: zoom, size: 48);
        expect({for (final group in groups) ...group.pins}, pins.toSet());
        expect(groups.fold(0, (sum, group) => sum + group.pins.length), 1000);
        final points = [
          for (final group in groups) const Epsg3857().latLngToOffset(group.place, zoom.toDouble()),
        ];
        for (final (index, a) in points.indexed) {
          for (final b in points.skip(index + 1)) {
            expect(max((a.dx - b.dx).abs(), (a.dy - b.dy).abs()), greaterThanOrEqualTo(48));
          }
        }
      }
    });

    test('puts a pin with the nearest group', () {
      // At zoom 0, the world is 256 pixels wide.
      final groups = groupPins([at(0, 0), at(0, 80), at(0, 50)], zoom: 0, size: 48);
      expect([for (final group in groups) group.pins.length], [1, 2]);
    });
  });
}
