import 'dart:async';
import 'dart:io';

import 'package:cityfix/data/device.dart';
import 'package:cityfix/data/photo.dart';
import 'package:cityfix/texts/english.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
// It comes with geocoding, which only a test has to look behind.
// ignore: depend_on_referenced_packages
import 'package:geocoding_platform_interface/geocoding_platform_interface.dart' as addresses;
import 'package:geolocator/geolocator.dart';
import 'package:image/image.dart' as image;
import 'package:latlong2/latlong.dart';

/// The location service of a phone. Each part gives what the test wants, throws or takes forever.
class FakeLocation extends GeolocatorPlatform {
  Future<bool> Function() enabled = () async => true;
  Future<LocationPermission> Function() check = () async => LocationPermission.whileInUse;
  Future<LocationPermission> Function() request = () async => LocationPermission.whileInUse;
  Future<Position> Function() current = () async => position(3.139, 101.6869);
  Future<Position?> Function() last = () async => null;
  Future<bool> Function(String which) open = (_) async => true;

  @override
  Future<bool> isLocationServiceEnabled() => enabled();
  @override
  Future<LocationPermission> checkPermission() => check();
  @override
  Future<LocationPermission> requestPermission() => request();
  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) => current();
  @override
  Future<Position?> getLastKnownPosition({bool forceLocationManager = false}) => last();
  @override
  Future<bool> openAppSettings() => open('app');
  @override
  Future<bool> openLocationSettings() => open('location');

  static Position position(double latitude, double longitude, {Duration age = Duration.zero}) =>
      Position(
        latitude: latitude,
        longitude: longitude,
        timestamp: DateTime.now().subtract(age),
        accuracy: 5,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
}

/// What a phone finds addresses with.
class FakeAddresses extends addresses.GeocodingPlatformFactory {
  FakeAddresses(this.find);

  final Future<List<addresses.Placemark>> Function(double latitude, double longitude) find;

  @override
  addresses.Geocoding createGeocoding(addresses.GeocodingCreationParams params) =>
      _FakeGeocoding(params, find);
}

class _FakeGeocoding extends addresses.Geocoding {
  _FakeGeocoding(super.params, this.find) : super.implementation();

  final Future<List<addresses.Placemark>> Function(double latitude, double longitude) find;

  @override
  Future<List<addresses.Placemark>> placemarkFromCoordinates(
    double latitude,
    double longitude, {
    Locale? locale,
  }) => find(latitude, longitude);
}

Future<Never> forever() => Completer<Never>().future;

void main() {
  final device = Device();

  group('locate', () {
    late FakeLocation phone;
    setUp(() => GeolocatorPlatform.instance = phone = FakeLocation());

    /// What it ends with, and after how long.
    Future<(Object, Duration)> locate(WidgetTester tester) async {
      final start = tester.binding.clock.now();
      Object? found;
      Future<void> look() async {
        try {
          found = await device.locate();
        } on NoPlaceException catch (error) {
          found = error.reason;
        }
      }

      unawaited(look());
      while (found == null) {
        await tester.pump(const Duration(seconds: 1));
      }
      return (found!, tester.binding.clock.now().difference(start));
    }

    testWidgets('finds the phone', (tester) async {
      final (found, _) = await locate(tester);
      expect(found, const LatLng(3.139, 101.6869));
    });

    testWidgets('asks the user only if it is not known yet', (tester) async {
      var asked = 0;
      phone
        ..check = (() async => LocationPermission.denied)
        ..request = () async {
          asked++;
          return LocationPermission.whileInUse;
        };
      expect((await locate(tester)).$1, isA<LatLng>());
      expect(asked, 1);
      phone.check = () async => LocationPermission.deniedForever;
      expect((await locate(tester)).$1, NoPlace.denied);
      expect(asked, 1);
    });

    final cases = <String, (void Function(FakeLocation), NoPlace)>{
      'location is off': ((phone) => phone.enabled = () async => false, NoPlace.off),
      'the user says no': (
        (phone) => phone
          ..check = (() async => LocationPermission.denied)
          ..request = () async => LocationPermission.denied,
        NoPlace.denied,
      ),
      'the user does not answer': (
        (phone) => phone
          ..check = (() async => LocationPermission.denied)
          ..request = forever,
        NoPlace.denied,
      ),
      'the question throws': (
        (phone) => phone
          ..check = (() async => LocationPermission.denied)
          ..request = () async => throw const PermissionRequestInProgressException('Already'),
        NoPlace.denied,
      ),
      'there is no service': (
        (phone) => phone.enabled = () async => throw MissingPluginException(),
        NoPlace.notFound,
      ),
      'the service is not there at all': (
        (phone) => phone.enabled = () => throw UnsupportedError('No'),
        NoPlace.notFound,
      ),
      'nothing answers': ((phone) => phone.enabled = forever, NoPlace.notFound),
      'the search throws': (
        (phone) => phone.current = () async => throw const LocationServiceDisabledException(),
        NoPlace.notFound,
      ),
      'nothing is found': ((phone) => phone.current = forever, NoPlace.notFound),
      'the last place takes forever as well': (
        (phone) => phone
          ..current = forever
          ..last = forever,
        NoPlace.notFound,
      ),
      'the last place throws as well': (
        (phone) => phone
          ..current = forever
          ..last = () => throw UnsupportedError('Not in a browser'),
        NoPlace.notFound,
      ),
      'the last place is old': (
        (phone) => phone
          ..current = forever
          ..last = (() async => FakeLocation.position(1, 2, age: const Duration(hours: 1))),
        NoPlace.notFound,
      ),
    };
    for (final MapEntry(key: name, value: (change, reason)) in cases.entries) {
      testWidgets('ends in time if $name', (tester) async {
        change(phone);
        final (found, time) = await locate(tester);
        expect(found, reason);
        expect(time, lessThanOrEqualTo(const Duration(seconds: 33)));
      });
    }

    testWidgets('falls back on where the phone was a moment ago', (tester) async {
      phone
        ..current = forever
        ..last = (() async => FakeLocation.position(1, 2, age: const Duration(minutes: 5)));
      final (found, time) = await locate(tester);
      expect(found, const LatLng(1, 2));
      expect(time, lessThanOrEqualTo(const Duration(seconds: 33)));
    });
  });

  test('opens the settings that are the reason', () async {
    final opened = <String>[];
    final phone = GeolocatorPlatform.instance = FakeLocation();
    phone.open = (which) async {
      opened.add(which);
      return true;
    };
    await device.openSettings(NoPlace.off);
    await device.openSettings(NoPlace.denied);
    expect(opened, ['location', 'app']);
    phone.open = (_) => throw UnsupportedError('Not here');
    await device.openSettings(NoPlace.denied);
  });

  group('addressOf', () {
    const place = LatLng(3.139, 101.6869);
    void finds(Future<List<addresses.Placemark>> Function(double, double) find) =>
        addresses.GeocodingPlatformFactory.instance = FakeAddresses(find);

    testWidgets('gives an address in one line', (tester) async {
      finds((latitude, longitude) async {
        expect((latitude, longitude), (3.139, 101.6869));
        return const [
          addresses.Placemark(
            street: 'Jalan Ampang',
            locality: 'Kuala Lumpur',
            administrativeArea: 'Kuala Lumpur',
          ),
          addresses.Placemark(street: 'Another'),
        ];
      });
      expect(await device.addressOf(place), 'Jalan Ampang, Kuala Lumpur');
      finds((_, _) async => const [addresses.Placemark(street: '', locality: 'Ipoh')]);
      expect(await device.addressOf(place), 'Ipoh');
    });

    testWidgets('gives nothing if there is nothing, within seconds', (tester) async {
      for (final find in <Future<List<addresses.Placemark>> Function(double, double)>[
        (_, _) async => const [],
        (_, _) async => const [addresses.Placemark(street: '')],
        (_, _) async => throw PlatformException(code: 'IO_ERROR'),
        (_, _) => throw UnsupportedError('Not here'),
        (_, _) => forever(),
      ]) {
        finds(find);
        var done = false;
        final looking = device.addressOf(place).whenComplete(() => done = true);
        await tester.pump(const Duration(seconds: 5));
        expect(done, isTrue);
        expect(await looking, isNull);
      }
    });
  });

  group('a photo', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late Directory folder;
    late String file;
    late List<MethodCall> calls;

    setUp(() {
      folder = Directory.systemTemp.createTempSync('cityfix');
      file = '${folder.path}/photo.jpg';
      File(file).writeAsBytesSync(image.encodeJpg(image.Image(width: 40, height: 20)));
      calls = [];
      addTearDown(() => folder.deleteSync(recursive: true));
    });

    void answers(Object? Function(MethodCall call) answer) {
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('plugins.flutter.io/image_picker');
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return answer(call);
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }

    test('comes from the camera or the gallery, ready to send', () async {
      answers((_) => file);
      for (final camera in [true, false]) {
        final photo = await device.pickPhoto(camera: camera);
        expect(image.decodeJpg(photo!)!.width, 40);
        final small = await device.pickPhoto(camera: camera, longestSide: 20);
        expect(image.decodeJpg(small!)!.width, 20);
      }
      expect([for (final call in calls) (call.arguments as Map)['source']], [0, 0, 1, 1]);
      expect((calls.first.arguments as Map)['requestFullMetadata'], isFalse);
    });

    test('is none if the user chose none', () async {
      answers((_) => null);
      expect(await device.pickPhoto(camera: false), isNull);
    });

    test('can fail for reasons that the user can read', () async {
      for (final (code, message) in [
        ('camera_access_denied', 'may not use the camera'),
        ('camera_access_restricted', 'may not use the camera'),
        ('photo_access_denied', 'may not see your photos'),
        ('no_available_camera', 'no camera'),
        ('already_active', 'other photo first'),
        ('something_else', "can't be opened"),
      ]) {
        answers((_) => throw PlatformException(code: code));
        await expectLater(
          device.pickPhoto(camera: true),
          throwsA(
            isA<PhotoException>().having(
              (e) => e.message(const EnglishAppTexts()),
              'message',
              contains(message),
            ),
          ),
        );
      }
      answers((_) => '${folder.path}/gone.jpg');
      await expectLater(device.pickPhoto(camera: false), throwsA(isA<PhotoException>()));
      File(file).writeAsStringSync('Not a photo');
      answers((_) => file);
      await expectLater(device.pickPhoto(camera: false), throwsA(isA<PhotoException>()));
    });

    test('is not taken where there is no camera', () async {
      answers((_) => file);
      for (final platform in TargetPlatform.values) {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final hasCamera = [TargetPlatform.android, TargetPlatform.iOS].contains(platform);
        expect(device.hasCamera, hasCamera);
        if (hasCamera) continue;
        await expectLater(device.pickPhoto(camera: true), throwsA(isA<PhotoException>()));
        expect(await device.pickPhoto(camera: false), isNotNull);
      }
      expect([for (final call in calls) (call.arguments as Map)['source']], everyElement(1));
    });

    test('is not lost if Android closed the app meanwhile', () async {
      answers((_) => {'type': 'image', 'path': file});
      expect(image.decodeJpg((await device.lostPhoto())!)!.width, 40);
      expect(calls.single.method, 'retrieve');
      answers((_) => null);
      expect(await device.lostPhoto(), isNull);
      answers((_) => {'type': 'image', 'errorCode': 'no', 'errorMessage': 'No'});
      expect(await device.lostPhoto(), isNull);
      answers((_) => throw PlatformException(code: 'no'));
      expect(await device.lostPhoto(), isNull);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      calls.clear();
      expect(await device.lostPhoto(), isNull);
      expect(calls, isEmpty);
    });
  });
}
