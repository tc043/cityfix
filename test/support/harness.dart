import 'dart:convert';
import 'dart:typed_data';

import 'package:cityfix/app.dart';
import 'package:cityfix/data/device.dart';
import 'package:cityfix/data/local_store.dart';
import 'package:cityfix/data/photo.dart';
import 'package:cityfix/data/session.dart';
import 'package:cityfix/data/settings.dart';
import 'package:cityfix_server/testing.dart';
import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'real_things.dart';

export 'package:cityfix_server/testing.dart';
export 'package:cityfix_shared/cityfix_shared.dart';

/// The names of the days and months. An app loads them with its first page.
Future<void> loadDates() => GlobalMaterialLocalizations.delegate.load(const Locale('en'));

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

  /// Why the user went to the settings.
  NoPlace? settingsFor;

  @override
  bool hasCamera = true;
  @override
  bool hasSettings = true;

  @override
  VoidCallback? loadNewVersion;

  /// What [locate] waits for, if the phone takes its time.
  Future<void>? finding;

  @override
  Future<LatLng> locate() async {
    await finding;
    return place ?? (throw NoPlaceException(reason));
  }

  @override
  Future<void> openSettings(NoPlace reason) async => settingsFor = reason;

  @override
  Future<String?> addressOf(LatLng place) async => address;
  @override
  Future<Uint8List?> pickPhoto({required bool camera, int longestSide = 1600}) async =>
      photoProblem == null ? photo : throw photoProblem!;
  @override
  Future<Uint8List?> lostPhoto({int longestSide = 1600}) async {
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
  final store = LocalStore.inMemory();
  Session? _session;

  Session get session => _session!;

  /// Starts the app on a screen of [size], with letters [textScale] times as large. With [name],
  /// this user is new and logged in.
  static Future<Harness> start(
    WidgetTester tester, {
    String? name,
    Role role = Role.user,
    Size size = const Size(390, 844),
    double? textScale,
    ThemeMode theme = ThemeMode.light,
    TestServer? server,
    FakeDevice? device,
    bool offline = false,
  }) async {
    final harness = Harness._(tester, server ?? TestServer(), device ?? FakeDevice());
    await tester.runAsync(loadFonts);
    PhotosFrom.client = harness.server.httpClient;
    imageCache
      ..clear()
      ..clearLiveImages();
    addTearDown(harness._close);
    harness._show(size, textScale);
    final saved = <String, Object>{'theme': theme.name, 'server': '${TestServer.address}'};
    if (name != null) {
      // The first name makes the email.
      final user = await harness.server.join(name.split(' ').first, role: role);
      if (name.contains(' ')) await user.rename(name);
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
    _session?.dispose();
    _session = Session(await SharedPreferences.getInstance(), httpClient: server.httpClient);
    await tester.pumpWidget(
      CityFixApp(session: session, store: store, device: device, tiles: _NoTiles()),
    );
    await settle();
  }

  void _close() {
    _session?.dispose();
    store.close();
    server.close();
    tester.view.reset();
    tester.platformDispatcher.clearAllTestValues();
  }

  void _show(Size? size, double? textScale) {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
    }
    if (textScale != null) tester.platformDispatcher.textScaleFactorTestValue = textScale;
  }

  /// Turns the phone, or changes what the user can choose, while the app is open.
  Future<void> show({Size? size, double? textScale, ThemeMode? theme}) async {
    _show(size, textScale);
    if (theme != null) read<Settings>().themeMode = theme;
    await settle();
  }

  /// What the app provides, such as `read<Outbox>()`.
  T read<T>() => tester.element(find.byType(MaterialApp)).read<T>();

  /// The network goes away, or comes back. The app only sees that when it asks for something.
  void goOffline() => server.offline = true;
  void goOnline() => server.offline = false;

  /// The user goes to another app.
  Future<void> leave() =>
      _go(const [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);

  /// The user comes back from another app.
  Future<void> comeBack() =>
      _go(const [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);

  Future<void> _go(List<AppLifecycleState> states) async {
    states.forEach(tester.binding.handleAppLifecycleStateChanged);
    // Nothing is drawn while the app is away.
    if (states.last == AppLifecycleState.resumed) await settle();
  }

  /// Lets everything that was started come to its end, also the photos: they are decoded outside of
  /// the time that a test controls.
  Future<void> settle() async {
    var waits = 0;
    for (var frames = 0; frames < 1000; frames++) {
      while (imageCache.pendingImageCount > 0 && waits++ < 300) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 100));
      if (!tester.binding.hasScheduledFrame) return;
    }
    fail('Something on the screen never stops moving');
  }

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
