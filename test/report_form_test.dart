import 'dart:async';

import 'package:cityfix/data/device.dart';
import 'package:cityfix/data/local_store.dart';
import 'package:cityfix/data/no_store.dart';
import 'package:cityfix/data/notices.dart';
import 'package:cityfix/data/outbox.dart';
import 'package:cityfix/data/photo.dart';
import 'package:cityfix/data/report_events.dart';
import 'package:cityfix/data/settings.dart';
import 'package:cityfix/screens/edit_profile_screen.dart';
import 'package:cityfix/screens/login_screen.dart';
import 'package:cityfix/screens/report_form_screen.dart';
import 'package:cityfix/texts/english.dart';
import 'package:cityfix/widgets/forms.dart';
import 'package:cityfix/widgets/map_tiles.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'support/harness.dart';
import 'support/reports.dart';
import 'support/sizes.dart';
import 'support/slow_server.dart';
import 'support/unsteady_server.dart';

/// A phone that takes its time.
class SlowDevice extends FakeDevice {
  /// What the next answers wait for.
  Completer<void>? findingAddress;
  Completer<void>? picking;

  /// The places whose address was asked for.
  final asked = <LatLng>[];

  @override
  Future<String?> addressOf(LatLng place) async {
    asked.add(place);
    await findingAddress?.future;
    return super.addressOf(place);
  }

  @override
  Future<Uint8List?> pickPhoto({required bool camera, int longestSide = 1600}) async {
    await picking?.future;
    return super.pickPhoto(camera: camera, longestSide: longestSide);
  }
}

/// A phone without any room.
class FullStore extends NoStore {
  @override
  bool get keeps => true;
}

const penang = LatLng(5.4141, 100.3288);
final map = find.byType(FlutterMap);
final pin = find.byIcon(Icons.location_pin);
final sendButton = find.text('Send report');

extension on Harness {
  Future<void> openForm() async {
    await tap('Reports');
    await tap(find.byType(FloatingActionButton));
  }

  /// The form with another store, such as in a browser.
  Future<void> openFormWith(LocalStore store) => openPage(
    ChangeNotifierProvider(
      create: (context) => Outbox(session, store, context.read<ReportEvents>()),
      child: const ReportFormScreen(),
    ),
  );

  /// Taps the map a little beside its middle.
  Future<void> tapMap([Offset beside = const Offset(30, -20)]) async {
    await tester.ensureVisible(map);
    await settle();
    await tester.tapAt(tester.getCenter(map) + beside);
    await wait();
  }

  /// A tap on the map could be the first of two.
  Future<void> wait() async {
    await tester.pump(const Duration(milliseconds: 400));
    await settle();
  }

  LatLng get center => MapCamera.of(tester.element(find.byType(TileLayer))).center;

  Future<List<Report>> get reports async => (await session.client.reports(mine: true)).items;

  Outbox get outbox => read<Outbox>();
}

void main() {
  testAllSizes('fits', (tester, size, theme) async {
    final device = SlowDevice()
      ..place = null
      ..address = longText;
    final harness = await Harness.start(
      tester,
      name: 'Ann',
      size: size,
      theme: theme,
      device: device,
    );
    await harness.openForm();
    device.photoProblem = PhotoException((_) => 'CityFix may not use the camera.');
    await harness.tap('Take a photo');
    expect(find.text('CityFix may not use the camera.'), findsOneWidget);
    await harness.tap(sendButton);
    device.photoProblem = null;
    await harness.tap('Choose a photo');
    await harness.tapMap();
    expect(find.text(longText), findsOneWidget);
    // With the keyboard, all of it can still be reached.
    tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.45);
    await harness.type('What is the problem?', longText * 2);
    await harness.tap(sendButton);
    expect(find.text('Please use at most 2000 characters'), findsOneWidget);
    await harness.type('What is the problem?', longText);
    await harness.tap(sendButton);
    expect(find.byType(ReportFormScreen), findsNothing);
    expect((await harness.reports).single.description, longText.trim());
  });

  group('The place', () {
    testWidgets('is where the phone is, and is kept for the next time', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      harness.device.place = penang;
      await harness.openForm();
      await harness.wait();
      expect(pin, findsOneWidget);
      expect(harness.center, penang);
      expect(find.text('Jalan Ampang, Kuala Lumpur'), findsOneWidget);
      await harness.type('What is the problem?', 'Hole');
      await harness.tap(sendButton);
      final report = (await harness.reports).single;
      expect(LatLng(report.latitude, report.longitude), penang);
      expect(report.address, 'Jalan Ampang, Kuala Lumpur');

      harness.device.place = null;
      // The message lies on the button for a moment.
      await tester.pump(const Duration(seconds: 5));
      await harness.settle();
      await harness.tap(find.byType(FloatingActionButton));
      expect(harness.center, penang);
      expect(pin, findsNothing);
    });

    testWidgets('has a map at once, while the phone still looks', (tester) async {
      final finding = Completer<void>();
      final device = FakeDevice()..finding = finding.future;
      final harness = await Harness.start(tester, name: 'Ann', device: device);
      await harness.openForm();
      expect(harness.center, const LatLng(3.139, 101.6869));
      expect(find.textContaining('Looking for your location'), findsOneWidget);
      device.place = penang;
      finding.complete();
      await harness.wait();
      expect(harness.center, penang);
    });

    testWidgets('starts with the area of the server if the phone was never found', (tester) async {
      const perak = Area(south: 3.6, west: 100.3, north: 5.9, east: 101.8);
      final server = SlowServer(area: perak);
      final app = await Harness.start(tester, name: 'Ann', server: server);
      app.device.place = null;
      await app.openForm();
      expect(app.center.latitude, closeTo(4.75, 0.1));
      expect(app.center.longitude, closeTo(101.05, 0.1));
      // Nobody put it there.
      expect(pin, findsNothing);
      await app.type('What is the problem?', 'Hole');
      await app.tap('Put the pin in the middle');
      await app.tap(sendButton);
      expect(await app.reports, hasLength(1));

      // If it comes late, it pulls the map away neither from the finger nor from the user.
      server.slow.add('/api/about');
      await app.tap(find.byType(FloatingActionButton));
      await tester.drag(map, const Offset(60, 40));
      await app.wait();
      final before = app.center;
      server.waiting.single.complete();
      await app.wait();
      expect(app.center, before);
      await tester.pageBack();
      await app.settle();

      server.waiting.clear();
      app.device.place = penang;
      await app.tap(find.byType(FloatingActionButton));
      await app.wait();
      server.waiting.single.complete();
      await app.wait();
      expect(app.center, penang);
      await tester.pageBack();
      await app.settle();

      // From now on, nobody has to ask.
      server.requests.clear();
      await app.tap(find.byType(FloatingActionButton));
      expect(app.center, penang);
      expect(server.requests['GET /api/about'], isNull);
    });

    for (final reason in NoPlace.values) {
      testWidgets('can be chosen when there is none: ${reason.name}', (tester) async {
        final harness = await Harness.start(tester, name: 'Ann');
        harness.device
          ..place = null
          ..reason = reason;
        await harness.openForm();
        expect(find.textContaining(reason.message(const EnglishAppTexts())), findsOneWidget);
        await harness.type('What is the problem?', 'Hole');
        await harness.tap(sendButton);
        expect(find.text('Please tap the map where the problem is.'), findsOneWidget);
        expect(await harness.reports, isEmpty);
        // To look around is not to choose.
        await tester.drag(map, const Offset(60, 40));
        await harness.wait();
        await harness.tap(sendButton);
        expect(find.byType(ReportFormScreen), findsOneWidget);
        await harness.tapMap(Offset.zero);
        expect(find.text('Please tap the map where the problem is.'), findsNothing);
        final chosen = harness.center;
        await harness.tap(sendButton);
        final report = (await harness.reports).single;
        expect(report.latitude, closeTo(chosen.latitude, 1e-4));
        expect(report.longitude, closeTo(chosen.longitude, 1e-4));
      });
    }

    testWidgets('that was tapped stays when the phone is found later', (tester) async {
      final finding = Completer<void>();
      final device = FakeDevice()
        ..finding = finding.future
        ..address = null;
      final harness = await Harness.start(tester, name: 'Ann', device: device);
      await harness.openForm();
      await harness.tapMap();
      final before = harness.center;
      final pinBefore = tester.getCenter(pin);
      device.place = penang;
      finding.complete();
      await harness.wait();
      expect(harness.center, before);
      expect(tester.getCenter(pin), pinBefore);
      // The button is for that.
      await harness.tap('My location');
      await harness.wait();
      expect(harness.center, penang);
    });

    testWidgets('does not jump there while the user looks around', (tester) async {
      final finding = Completer<void>();
      final device = FakeDevice()..finding = finding.future;
      final harness = await Harness.start(tester, name: 'Ann', device: device);
      await harness.openForm();
      await tester.drag(map, const Offset(60, 40));
      await harness.wait();
      final before = harness.center;
      device.place = penang;
      finding.complete();
      await harness.wait();
      expect(harness.center, before);
      expect(pin, findsNothing);
    });

    testWidgets('of the phone can be asked for again', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      harness.device
        ..place = null
        ..reason = NoPlace.off;
      await harness.openForm();
      harness.device.place = penang;
      await harness.tap('My location');
      await harness.wait();
      expect(harness.center, penang);
      expect(find.textContaining(NoPlace.off.message(const EnglishAppTexts())), findsNothing);
    });

    testWidgets('opens the settings if they are the reason', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      final device = harness.device..place = null;
      await harness.openForm();
      for (final reason in [NoPlace.off, NoPlace.denied]) {
        device.reason = reason;
        await harness.tap('My location');
        await harness.tap('Open settings');
        expect(device.settingsFor, reason);
      }
      device.reason = NoPlace.notFound;
      await harness.tap('My location');
      expect(find.text('Open settings'), findsNothing);
      device
        ..reason = NoPlace.denied
        ..hasSettings = false;
      await harness.tap('My location');
      expect(find.text('Open settings'), findsNothing);
    });

    testWidgets('can be chosen with the keyboard alone', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      harness.device.place = null;
      await harness.openForm();
      await harness.type('What is the problem?', 'Hole');
      Future<void> press(LogicalKeyboardKey key, {String? character}) async {
        await tester.sendKeyEvent(key, character: character);
        await harness.settle();
      }

      Future<void> tabTo(Finder what) async {
        for (var i = 0; i < 20 && !Focus.of(tester.element(what)).hasPrimaryFocus; i++) {
          await press(LogicalKeyboardKey.tab);
        }
        expect(Focus.of(tester.element(what)).hasPrimaryFocus, isTrue);
      }

      final start = harness.center;
      await tabTo(find.byType(MapCredit));
      await press(LogicalKeyboardKey.arrowUp);
      expect(harness.center.latitude, greaterThan(start.latitude));
      final zoom = MapCamera.of(tester.element(find.byType(MapCredit))).zoom;
      await press(LogicalKeyboardKey.equal, character: '+');
      expect(MapCamera.of(tester.element(find.byType(MapCredit))).zoom, zoom + 1);
      final chosen = harness.center;
      await tabTo(find.text('Put the pin in the middle'));
      await press(LogicalKeyboardKey.enter);
      expect(pin, findsOneWidget);
      await tabTo(sendButton);
      await press(LogicalKeyboardKey.enter);
      final report = (await harness.reports).single;
      expect(report.latitude, closeTo(chosen.latitude, 1e-9));
      expect(report.longitude, closeTo(chosen.longitude, 1e-9));
    });

    testWidgets('is on a map with a name, and a screen reader says what is wrong', (tester) async {
      final semantics = tester.ensureSemantics();
      final harness = await Harness.start(tester, name: 'Ann');
      harness.device.place = null;
      await harness.openForm();
      final named = find.semantics.byLabel('Map\n© OpenStreetMap contributors');
      expect(named, findsOne);
      await harness.type('What is the problem?', 'Hole');
      await harness.tap(sendButton);
      expect(
        tester.getSemantics(find.text('Please tap the map where the problem is.')),
        // And no more than that: the texts below it change with every tap.
        isSemantics(label: 'Please tap the map where the problem is.', isLiveRegion: true),
      );
      // To tap the map without saying where is to tap its middle.
      tester.semantics.tap(named);
      await harness.wait();
      await harness.tap(sendButton);
      final report = (await harness.reports).single;
      expect(report.latitude, closeTo(3.139, 1e-3));
      expect(report.longitude, closeTo(101.6869, 1e-3));
      semantics.dispose();
    });

    testWidgets('has its address asked for at once, and does not wait for it', (tester) async {
      final device = SlowDevice()..place = null;
      final harness = await Harness.start(tester, name: 'Ann', device: device);
      for (final isSlow in [false, true]) {
        if (isSlow) device.findingAddress = Completer();
        await harness.openForm();
        await harness.type('What is the problem?', 'Hole');
        await tester.ensureVisible(map);
        await harness.settle();
        await tester.tapAt(tester.getCenter(map));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.ensureVisible(sendButton);
        await tester.pump();
        await tester.tap(sendButton);
        await harness.settle();
        expect((await harness.reports).first.address, isSlow ? isNull : device.address);
        // The message lies on the button for a moment.
        await tester.pump(const Duration(seconds: 5));
        await harness.settle();
      }
      device.findingAddress!.complete();
      await harness.settle();
    });

    testWidgets('does not get the address of the one before', (tester) async {
      final device = SlowDevice()
        ..place = null
        ..findingAddress = Completer();
      final harness = await Harness.start(tester, name: 'Ann', device: device);
      await harness.openForm();
      await harness.tapMap();
      final first = device.findingAddress!;
      final second = device.findingAddress = Completer();
      await harness.tapMap(const Offset(-80, 0));
      expect(device.asked, hasLength(2));
      first.complete();
      await harness.settle();
      expect(find.text(device.address!), findsNothing);
      second.complete();
      await harness.settle();
      expect(find.text(device.address!), findsOneWidget);
    });
  });

  group('A photo', () {
    testWidgets('can be added and removed', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await harness.openForm();
      await harness.type('What is the problem?', 'Hole');
      await harness.tap('Take a photo');
      expect(find.bySemanticsLabel('Your photo'), findsOneWidget);
      await harness.tap('Remove the photo');
      expect(find.bySemanticsLabel('Your photo'), findsNothing);
      harness.device.photo = null;
      await harness.tap('Choose a photo');
      expect(find.bySemanticsLabel('Your photo'), findsNothing);
      harness.device.photo = onePixel;
      await harness.tap('Choose a photo');
      await harness.tap(sendButton);
      expect((await harness.reports).single.photo, isNotNull);
    });

    testWidgets('that the server does not take is said there', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      harness.device.photo = Uint8List.fromList([1, 2, 3]);
      await harness.openForm();
      await harness.type('What is the problem?', 'Hole');
      await harness.tap('Choose a photo');
      // Three bytes are no picture for the preview either.
      expect(tester.takeException(), isNotNull);
      await harness.tap(sendButton);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Please choose a JPEG, PNG or WebP photo'), findsOneWidget);
      expect(find.text('Hole'), findsOneWidget);
    });

    testWidgets('holds the report until it is there', (tester) async {
      final device = SlowDevice()..picking = Completer();
      final harness = await Harness.start(tester, name: 'Ann', device: device);
      await harness.openForm();
      await harness.type('What is the problem?', 'Hole');
      await tester.tap(find.text('Take a photo'));
      await tester.pump();
      await tester.ensureVisible(sendButton);
      await tester.pump();
      await tester.tap(sendButton);
      await tester.pump();
      expect(harness.server.requests.keys.where((asked) => asked.startsWith('PUT')), isEmpty);
      expect(find.text('The photo is not ready yet'), findsOneWidget);
      // For whom it is stays on the phone only as long as it can get lost.
      expect(harness.read<Settings>().photoFor, contains('ann@example.org'));
      device.picking!.complete();
      await harness.settle();
      expect(harness.read<Settings>().photoFor, isNull);
      expect(find.text('The photo is not ready yet'), findsNothing);
      await harness.tap(sendButton);
      expect((await harness.reports).single.photo, isNotNull);
    });

    testWidgets('from before the phone closed the app is back', (tester) async {
      final device = SlowDevice()..picking = Completer();
      final harness = await Harness.start(tester, name: 'Ann', device: device);
      await harness.openForm();
      await tester.tap(find.text('Take a photo'));
      await tester.pump();
      device
        ..lost = onePixel
        ..hasCamera = false;
      await harness.open();
      await harness.openForm();
      expect(find.bySemanticsLabel('Your photo'), findsOneWidget);
      expect(harness.read<Settings>().photoFor, isNull);
      await harness.tap('Remove the photo');
      expect(find.text('Take a photo'), findsNothing);
      expect(find.text('Choose a photo'), findsOneWidget);
    });
  });

  testWidgets('A photo of a person that got lost does not turn up in a report', (tester) async {
    final device = SlowDevice()..picking = Completer();
    final harness = await Harness.start(tester, name: 'Ann', device: device);
    Future<void> openProfile() async {
      await harness.tap('Profile');
      await harness.tap('Edit profile');
    }

    await openProfile();
    await tester.tap(find.text('Take a photo'));
    await tester.pump();
    // Android closes the app to have enough memory for the camera.
    device.lost = onePixel;
    await harness.open();
    await harness.openForm();
    expect(find.bySemanticsLabel('Your photo'), findsNothing);
    await tester.pageBack();
    await harness.settle();
    await openProfile();
    expect(find.byType(EditProfileScreen), findsOneWidget);
    expect(find.bySemanticsLabel('Your photo'), findsOneWidget);
  });

  group('Sending', () {
    testWidgets('needs a description', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await harness.openForm();
      await harness.type('What is the problem?', '   ');
      await harness.tap(sendButton);
      expect(find.text('Please describe the problem').hitTestable(), findsOneWidget);
      await harness.type('What is the problem?', 'Hole');
      expect(find.text('Please describe the problem'), findsNothing);
    });

    testWidgets('shows the report in the list', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await harness.openForm();
      await harness.type('What is the problem?', 'Hole in the road');
      await harness.tap(sendButton);
      expect(find.byType(ReportFormScreen), findsNothing);
      expect(find.text('Reported. Thank you!'), findsOneWidget);
      expect(find.text('Hole in the road'), findsOneWidget);
    });

    testWidgets('waits for a network', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await harness.openForm();
      await harness.type('What is the problem?', 'Hole');
      harness.server.offline = true;
      await harness.tap(sendButton);
      expect(find.byType(ReportFormScreen), findsNothing);
      expect(find.textContaining('CityFix keeps it and sends it later'), findsOneWidget);
      expect(harness.outbox.waiting.single.description, 'Hole');
    });

    testWidgets('happens once for two taps', (tester) async {
      final server = UnsteadyServer();
      final harness = await Harness.start(tester, name: 'Ann', server: server);
      await harness.openForm();
      await harness.type('What is the problem?', 'Hole');
      await tester.ensureVisible(sendButton);
      await harness.settle();
      final wait = server.late['PUT'] = Completer();
      await tester.tap(sendButton);
      await tester.pump();
      await tester.tap(find.byType(FilledButton), warnIfMissed: false);
      // Nor can anything be changed that would not be sent.
      await tester.tap(find.text('Choose a photo'), warnIfMissed: false);
      await tester.pump();
      expect(find.bySemanticsLabel('Your photo'), findsNothing);
      wait.complete();
      await harness.settle();
      expect(server.requests.entries.where((e) => e.key.startsWith('PUT')).single.value, 1);
      expect(find.byType(ReportFormScreen), findsNothing);
    });

    testWidgets('again after a lost answer reports it once', (tester) async {
      final server = UnsteadyServer();
      final harness = await Harness.start(tester, name: 'Ann', server: server);
      await harness.openFormWith(NoStore());
      await harness.type('What is the problem?', 'Hole');
      await harness.tap('Choose a photo');
      server.lost = 'PUT';
      await harness.tap(sendButton);
      expect(find.byType(ReportFormScreen), findsOneWidget);
      expect(find.text('${const OfflineException()}'), findsOneWidget);
      expect(find.text('Hole'), findsOneWidget);
      expect(find.bySemanticsLabel('Your photo'), findsOneWidget);
      server.lost = null;
      await tester.pump(const Duration(seconds: 5));
      await harness.settle();
      await harness.tap(sendButton);
      expect(find.byType(ReportFormScreen), findsNothing);
      expect(await harness.reports, hasLength(1));
    });

    testWidgets('keeps everything when the server says no', (tester) async {
      final server = UnsteadyServer();
      final harness = await Harness.start(tester, name: 'Ann', server: server);
      await harness.openForm();
      await harness.type('What is the problem?', 'Hole');
      server.refused = 'PUT';
      await harness.tap(sendButton);
      expect(find.byType(ReportFormScreen), findsOneWidget);
      expect(find.text('Hole'), findsOneWidget);
      expect(find.text('Not today'), findsOneWidget);
      server.refused = null;
      await tester.pump(const Duration(seconds: 5));
      await harness.settle();
      await harness.tap(sendButton);
      expect(await harness.reports, hasLength(1));
    });

    testWidgets('goes on when the user leaves meanwhile', (tester) async {
      final server = UnsteadyServer();
      final harness = await Harness.start(tester, name: 'Ann', server: server);
      await harness.openForm();
      await harness.type('What is the problem?', 'Hole');
      await tester.ensureVisible(sendButton);
      await harness.settle();
      final wait = server.late['PUT'] = Completer();
      await tester.tap(sendButton);
      await tester.pump();
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ReportFormScreen), findsNothing);
      wait.complete();
      await harness.settle();
      expect(find.text('Reported. Thank you!'), findsOneWidget);
      expect(find.text('Hole'), findsOneWidget);
    });
  });

  group('When the server ends the session', () {
    Future<void> login(Harness harness) async {
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(ReportFormScreen), findsNothing);
      await harness.type('Email', 'ann@example.org');
      await harness.type('Password', 'password of Ann');
      await harness.tap('Log in');
    }

    testWidgets('a half-written report is there again after the login', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await harness.openForm();
      await harness.type('What is the problem?', 'Hole');
      await harness.tap('Choose a photo');
      await harness.tapMap();
      harness.server.db.execute('DELETE FROM sessions');
      await tester.pump(Notices.interval);
      await harness.settle();
      await login(harness);
      expect(find.text('Hole'), findsOneWidget);
      expect(find.bySemanticsLabel('Your photo'), findsOneWidget);
      expect(find.textContaining('to move the pin'), findsOneWidget);
      await harness.tap(sendButton);
      expect((await harness.reports).single.photo, isNotNull);
    });

    testWidgets('while it is sent, it is sent after the login', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await harness.openForm();
      await harness.type('What is the problem?', 'Hole');
      harness.server.db.execute('DELETE FROM sessions');
      await harness.tap(sendButton);
      expect(find.textContaining('CityFix keeps it and sends it later'), findsOneWidget);
      await login(harness);
      expect(find.byType(ReportFormScreen), findsNothing);
      expect((await harness.reports).single.description, 'Hole');
    });

    testWidgets('while it is sent from a browser, it is still there', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await harness.openFormWith(NoStore());
      await harness.type('What is the problem?', 'Hole');
      harness.server.db.execute('DELETE FROM sessions');
      await harness.tap(sendButton);
      await login(harness);
      expect(find.text('Hole'), findsOneWidget);
      expect(find.byType(FormProblem), findsNothing);
      await harness.tap(sendButton);
      expect((await harness.reports).single.description, 'Hole');
    });
  });

  group('Leaving', () {
    for (final (where, store) in [('in a browser', NoStore()), ('on a full phone', FullStore())]) {
      testWidgets('asks while the only report is being sent, $where', (tester) async {
        final server = UnsteadyServer();
        final harness = await Harness.start(tester, name: 'Ann', server: server);
        Future<void> pump() async {
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
        }

        Future<Completer<void>> sendAndGoBack() async {
          await tester.ensureVisible(sendButton);
          await harness.settle();
          final wait = server.late['PUT'] = Completer<void>();
          await tester.tap(sendButton);
          await pump();
          await tester.pageBack();
          await pump();
          expect(find.textContaining('Your report is still being sent'), findsOneWidget);
          return wait;
        }

        await harness.openFormWith(store);
        await harness.type('What is the problem?', 'Hole');
        server.lost = 'PUT';
        var wait = await sendAndGoBack();
        await tester.tap(find.text('Cancel'));
        await pump();
        wait.complete();
        await harness.settle();
        expect(find.text('${const OfflineException()}'), findsOneWidget);
        expect(find.text('Hole'), findsOneWidget);

        server.lost = null;
        wait = await sendAndGoBack();
        wait.complete();
        await harness.settle();
        expect(find.byType(ReportFormScreen), findsNothing);
        expect(find.text('Leave this page?'), findsNothing);
        expect(find.text('Reported. Thank you!'), findsOneWidget);
      });
    }

    testWidgets('an empty form does not ask', (tester) async {
      final harness = await Harness.start(tester, name: 'Ann');
      await harness.openForm();
      await harness.wait();
      await tester.pageBack();
      await harness.settle();
      expect(find.byType(ReportFormScreen), findsNothing);
    });

    for (final (what, enter) in <(String, Future<void> Function(Harness))>[
      ('a description', (harness) => harness.type('What is the problem?', 'Hole')),
      ('a photo', (harness) => harness.tap('Choose a photo')),
      ('a place', (harness) => harness.tapMap()),
    ]) {
      testWidgets('a form with $what asks', (tester) async {
        final harness = await Harness.start(tester, name: 'Ann');
        await harness.openForm();
        await enter(harness);
        await tester.pageBack();
        await harness.settle();
        await harness.tap('Cancel');
        expect(find.byType(ReportFormScreen), findsOneWidget);
        await tester.pageBack();
        await harness.settle();
        await harness.tap('Leave');
        expect(find.byType(ReportFormScreen), findsNothing);
      });
    }
  });
}
