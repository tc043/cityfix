import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Pins that are too close together to show each. They stand where the first one is.
class PinGroup {
  PinGroup(ReportPin first) : pins = [first], place = placeOf(first);

  final List<ReportPin> pins;
  final LatLng place;

  static LatLng placeOf(ReportPin pin) => LatLng(pin.latitude, pin.longitude);
}

/// Puts pins together so that at [zoom], and closer, no two groups are less than [size] pixels
/// apart both ways: signs of this size never cover each other. The order of the pins decides who is
/// with whom, so always give them in the same one.
List<PinGroup> groupPins(Iterable<ReportPin> pins, {required int zoom, required double size}) {
  const map = Epsg3857();
  // Squares of this size have one group at most, so only the squares around a pin matter.
  final groups = <(int, int), (Offset, PinGroup)>{};
  for (final pin in pins) {
    final at = map.latLngToOffset(PinGroup.placeOf(pin), zoom.toDouble());
    final (column, row) = ((at.dx / size).floor(), (at.dy / size).floor());
    PinGroup? nearest;
    var distance = double.infinity;
    for (var x = column - 1; x <= column + 1; x++) {
      for (var y = row - 1; y <= row + 1; y++) {
        final (center, group) = groups[(x, y)] ?? (Offset.infinite, null);
        final away = center - at;
        if (away.dx.abs() < size && away.dy.abs() < size && away.distance < distance) {
          nearest = group;
          distance = away.distance;
        }
      }
    }
    if (nearest == null) {
      groups[(column, row)] = (at, PinGroup(pin));
    } else {
      nearest.pins.add(pin);
    }
  }
  return [for (final (_, group) in groups.values) group];
}
