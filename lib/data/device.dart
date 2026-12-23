import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import 'photo.dart';

/// Why the app does not know where the user is.
enum NoPlace {
  off('Location is turned off on this device.'),
  denied('CityFix may not use your location.'),
  notFound("Your location can't be found right now.");

  const NoPlace(this.message);
  final String message;
}

class NoPlaceException implements Exception {
  const NoPlaceException(this.reason);
  final NoPlace reason;
}

/// The parts of the phone that the app uses. Tests put another one in its place.
class Device {
  /// Where the user is, or a [NoPlaceException]. It answers within half a minute.
  Future<LatLng> locate() async {
    if (!await Geolocator.isLocationServiceEnabled()) throw const NoPlaceException(NoPlace.off);
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw const NoPlaceException(NoPlace.denied);
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(timeLimit: Duration(seconds: 30)),
      );
      return LatLng(position.latitude, position.longitude);
    } on Exception {
      throw const NoPlaceException(NoPlace.notFound);
    }
  }

  /// The address of a place in one line, or null if it can't be found. Browsers and computers have
  /// nothing to find it with.
  Future<String?> addressOf(LatLng place) async {
    try {
      final found = await Geocoding().placemarkFromCoordinates(place.latitude, place.longitude);
      if (found.isEmpty) return null;
      final Placemark(:street, :locality, :administrativeArea) = found.first;
      final parts = {street, locality, administrativeArea}.nonNulls.where((p) => p.isNotEmpty);
      return parts.isEmpty ? null : parts.join(', ');
    } on Object {
      return null;
    }
  }

  /// A photo that is small enough to send, or null if the user chose none.
  Future<Uint8List?> pickPhoto({required bool camera}) async {
    final file = await ImagePicker().pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
    );
    return file == null ? null : shrinkPhoto(await file.readAsBytes());
  }
}
