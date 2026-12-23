import 'dart:convert';
import 'dart:typed_data';

import 'package:cityfix/app.dart';
import 'package:cityfix/data/device.dart';
import 'package:cityfix/data/local_store.dart';
import 'package:cityfix/data/photo.dart';
import 'package:cityfix/data/session.dart';
import 'package:cityfix_server/testing.dart';
import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'package:cityfix_server/testing.dart';
export 'package:cityfix_shared/cityfix_shared.dart';

/// A white PNG of one pixel.
final onePixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGP4DwQACfsD/fteaysAAAAASUVORK5CYII=',
);

/// A phone that does as it is told.
class FakeDevice implements Device {
  LatLng? place = const LatLng(3.139, 101.6869);
  NoPlace reason = NoPlace.denied;
  String? address = 'Jalan Ampang, Kuala Lumpur';
  Uint8List? photo = onePixel;

  /// What [pickPhoto] throws, if anything.
  PhotoException? photoProblem;

  /// The photo from before the system closed the app.
  Uint8List? lost;

  @override
  bool hasCamera = true;

  /// What [locate] waits for, if the phone takes its time.
  Future<void>? finding;

  @override
  Future<LatLng> locate() async {
    await finding;
    return place ?? (throw NoPlaceException(reason));
  }

  @override
  Future<String?> addressOf(LatLng place) async => address;
  @override
  Future<Uint8List?> pickPhoto({required bool camera}) async =>
      photoProblem == null ? photo : throw photoProblem!;
  @override
  Future<Uint8List?> lostPhoto() async {
    final photo = lost;
    lost = null;
    return photo;
  }
}

class _NoTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) => MemoryImage(onePixel);
}

/// The whole app, with the real server behind it in memory.
class Harness {
  Harness._(this.tester, this.server, this.device);

  final WidgetTester tester;
  final TestServer server;
  final FakeDevice device;
  late Session session;
  final store = LocalStore.inMemory();

  /// Starts the app on a screen of [size]. With [name], this user is new and logged in.
  static Future<Harness> start(
    WidgetTester tester, {
    String? name,
    Role role = Role.user,
    Size size = const Size(390, 844),
    ThemeMode theme = ThemeMode.light,
    TestServer? server,
    FakeDevice? device,
    bool offline = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final harness = Harness._(tester, server ?? TestServer(), device ?? FakeDevice());
    addTearDown(harness.server.close);
    addTearDown(harness.store.close);
    final saved = <String, Object>{'theme': theme.name, 'server': '${TestServer.address}'};
    if (name != null) {
      final user = await harness.server.join(name, role: role);
      saved['token'] = user.token!;
      saved['account'] = jsonEncode((await user.me()).toJson());
    }
    SharedPreferences.setMockInitialValues(saved);
    harness.server.offline = offline;
    await harness.open();
    return harness;
  }

  /// Opens the app, again if it was open before, with what the phone has kept.
  Future<void> open() async {
    await tester.pumpWidget(const SizedBox());
    session = Session(await SharedPreferences.getInstance(), httpClient: server.httpClient);
    await tester.pumpWidget(
      CityFixApp(session: session, store: store, device: device, tiles: _NoTiles()),
    );
    await settle();
  }

  /// Lets everything that was started come to its end.
  Future<void> settle() => tester.pumpAndSettle();

  Future<void> tap(Object what) async {
    final finder = what is Finder ? what : find.text(what as String);
    await tester.ensureVisible(finder.first);
    await tester.pump();
    await tester.tap(finder.first);
    await settle();
  }

  Future<void> type(String label, String text) async {
    final field = find.widgetWithText(TextFormField, label);
    await tester.ensureVisible(field);
    await tester.pump();
    await tester.enterText(field, text);
    await settle();
  }
}
