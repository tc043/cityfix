import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'map_tiles.dart';

/// How to write a place without an address.
String describePoint(double latitude, double longitude) =>
    '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

/// The address of a report, or its coordinates.
class PlaceLine extends StatelessWidget {
  const PlaceLine({
    super.key,
    this.address,
    required this.latitude,
    required this.longitude,
    this.maxLines,
  });

  PlaceLine.of(Report report, {Key? key, int? maxLines})
    : this(
        key: key,
        address: report.address,
        latitude: report.latitude,
        longitude: report.longitude,
        maxLines: maxLines,
      );

  final String? address;
  final double latitude;
  final double longitude;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      spacing: 4,
      children: [
        Icon(Icons.location_on_outlined, size: 18, color: color),
        Expanded(
          child: Text(
            address ?? describePoint(latitude, longitude),
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
            style: TextStyle(color: color),
          ),
        ),
      ],
    );
  }
}

/// A pin with its tip at [point]. The map is light in dark mode too, so the pin is always dark.
Marker placePin(BuildContext context, LatLng point) {
  final colors = Theme.of(context).colorScheme;
  final isDark = colors.brightness == Brightness.dark;
  return Marker(
    point: point,
    width: 48,
    height: 48,
    // The tip of the icon is at 22 of its 24 parts.
    alignment: const Alignment(0, -5 / 6),
    child: Icon(
      Icons.location_pin,
      size: 48,
      color: isDark ? colors.errorContainer : colors.error,
      semanticLabel: 'The place of the problem',
    ),
  );
}

/// A small map that shows where something is. A tap opens a large one to look around: this one
/// stands in a page that scrolls, and would catch the finger.
class SmallMap extends StatelessWidget {
  const SmallMap(this.point, {super.key});

  final LatLng point;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: SizedBox(
      height: 180,
      child: Stack(
        children: [
          _Map(point, moves: false),
          Positioned.fill(
            child: Semantics(
              button: true,
              label: 'Open the map',
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => _MapScreen(point)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _MapScreen extends StatelessWidget {
  const _MapScreen(this.point);

  final LatLng point;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Place')),
    body: _Map(point, moves: true),
  );
}

class _Map extends StatelessWidget {
  const _Map(this.point, {required this.moves});

  final LatLng point;
  final bool moves;

  @override
  Widget build(BuildContext context) => FlutterMap(
    // Another place needs another map, since a map looks at its first center only once.
    key: ValueKey(point),
    options: MapOptions(
      initialCenter: point,
      initialZoom: 16,
      minZoom: 2,
      maxZoom: 19,
      cameraConstraint: const CameraConstraint.containLatitude(),
      interactionOptions: InteractionOptions(
        flags: moves ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none,
        keyboardOptions: moves ? const KeyboardOptions() : const KeyboardOptions.disabled(),
      ),
    ),
    children: [
      const MapTiles(),
      MarkerLayer(markers: [placePin(context, point)]),
      const MapCredit(),
    ],
  );
}
