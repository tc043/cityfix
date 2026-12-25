import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../texts/texts.dart';
import 'photo.dart';
import 'reload.dart' if (dart.library.js_interop) 'reload_in_browser.dart' as platform;

/// Why the app does not know where the user is.
enum NoPlace {
  off,
  denied,
  notFound;

  String message(AppTexts texts) => switch (this) {
    off => texts.locationOff,
    denied => texts.locationDenied,
    notFound => texts.locationNotFound,
  };
}

class NoPlaceException implements Exception {
  const NoPlaceException(this.reason);
  final NoPlace reason;
}

/// The parts of the phone that the app uses. Tests put another one in its place.
class Device {
  /// How long the user has to answer and the phone has to look, together.
  static const _locateLimit = Duration(seconds: 30);

  /// Where the user is, or a [NoPlaceException]. It answers within about half a minute, even if
  /// nobody answers the question whether the app may know.
  Future<LatLng> locate() async {
    var reason = NoPlace.notFound;
    Future<LatLng> look() async {
      if (!await Geolocator.isLocationServiceEnabled()) throw const NoPlaceException(NoPlace.off);
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        // For as long as the user has not said yes.
        reason = NoPlace.denied;
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const NoPlaceException(NoPlace.denied);
      }
      reason = NoPlace.notFound;
      return _latLng(
        await Geolocator.getCurrentPosition(
          // Or the phone would go on looking when nobody waits any more.
          locationSettings: const LocationSettings(timeLimit: _locateLimit),
        ),
      );
    }

    try {
      return await look().timeout(_locateLimit);
    } on NoPlaceException {
      rethrow;
    } on Object {
      // Whatever a service throws, or no answer in time.
      final last = reason == NoPlace.denied ? null : await _lastPlace();
      return last ?? (throw NoPlaceException(reason));
    }
  }

  /// Where the phone was found a short while ago. Where it was before that says nothing about the
  /// problem that the user stands in front of.
  Future<LatLng?> _lastPlace() async {
    try {
      final last = await Geolocator.getLastKnownPosition().timeout(const Duration(seconds: 2));
      if (last == null) return null;
      final age = DateTime.now().difference(last.timestamp);
      return age < const Duration(minutes: 15) ? _latLng(last) : null;
    } on Object {
      return null;
    }
  }

  /// Whether [openSettings] can do it. A page can't open the settings of its browser.
  bool get hasSettings => !kIsWeb;

  /// Opens the settings where the user can turn on what [locate] did not get.
  Future<void> openSettings(NoPlace reason) async {
    try {
      await (reason == NoPlace.off
          ? Geolocator.openLocationSettings()
          : Geolocator.openAppSettings());
    } on Object {
      // The message has said it as well.
    }
  }

  /// Gets the newest version of the app, or null if a page of the app can't do that. In a browser, it
  /// is enough to load the page again.
  VoidCallback? get loadNewVersion => platform.reload;

  LatLng _latLng(Position position) => LatLng(position.latitude, position.longitude);

  /// The address of a place in one line, or null if it can't be found within a few seconds.
  /// Browsers and computers have nothing to find it with.
  Future<String?> addressOf(LatLng place) async {
    try {
      final found = await Geocoding()
          .placemarkFromCoordinates(place.latitude, place.longitude)
          .timeout(const Duration(seconds: 5));
      if (found.isEmpty) return null;
      final Placemark(:street, :locality, :administrativeArea) = found.first;
      final parts = {street, locality, administrativeArea}.nonNulls.where((p) => p.isNotEmpty);
      return parts.isEmpty ? null : parts.join(', ');
    } on Object {
      return null;
    }
  }

  /// Whether [pickPhoto] can take one. On a computer, and in a browser there, it can only be chosen.
  bool get hasCamera =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  /// A photo, at most [longestSide] pixels long, or null if the user chose none. Throws a
  /// [PhotoException] if the app may not use the camera or the photos, or can't open this one.
  Future<Uint8List?> pickPhoto({required bool camera, int longestSide = 1600}) async {
    if (camera && !hasCamera) throw PhotoException((texts) => texts.noCamera);
    final Uint8List bytes;
    try {
      final file = await ImagePicker().pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        // With it, an iPhone would ask whether the app may see all photos.
        requestFullMetadata: false,
      );
      if (file == null) return null;
      bytes = await file.readAsBytes();
    } on PlatformException catch (error) {
      throw PhotoException(
        (texts) => switch (error.code) {
          'camera_access_denied' || 'camera_access_restricted' => texts.cameraDenied,
          'photo_access_denied' || 'photo_access_restricted' => texts.photosDenied,
          'no_available_camera' => texts.noCamera,
          'already_active' => texts.otherPhotoFirst,
          _ => texts.photoNotOpened,
        },
      );
    } on Object {
      throw PhotoException((texts) => texts.photoNotOpened);
    }
    return shrinkPhoto(bytes, longestSide: longestSide);
  }

  /// Android may close the app to have enough memory for the camera. This is the photo that was
  /// taken then, once, or null. Ask for it when a page that can use a photo opens.
  Future<Uint8List?> lostPhoto({int longestSide = 1600}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final file = (await ImagePicker().retrieveLostData()).file;
      if (file == null) return null;
      return await shrinkPhoto(await file.readAsBytes(), longestSide: longestSide);
    } on Object {
      return null;
    }
  }
}
