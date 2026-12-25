import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/device.dart';
import '../data/session.dart';
import '../data/settings.dart';
import '../texts/texts.dart';
import 'map_tiles.dart';
import 'place.dart';

/// Where a problem is: where the phone was found, or where the user tapped the map.
typedef Place = ({LatLng point, String? address, bool isTapped});

/// A map to put a pin on. The pin goes where the phone is found, unless the user was faster. There
/// is none before that, so that nobody sends a place they did not mean.
class PlacePicker extends StatefulWidget {
  const PlacePicker({super.key, required this.onChanged, this.error});

  /// Called with every new place, and once more when its address is known.
  final ValueChanged<Place> onChanged;
  final String? error;

  @override
  State<PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<PlacePicker> {
  final _map = MapController();
  Place? _place;

  /// Whether the user has moved the map, or tapped it, while the phone looks for itself.
  bool _isMoved = false;
  bool _isTapped = false;
  bool _locating = false;
  NoPlace? _notFound;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _ready() {
    if (context.read<Settings>().lastPlace == null) unawaited(_showArea());
    unawaited(_locate(asked: false));
  }

  /// The server takes no report from outside of its area, if it has one.
  Future<void> _showArea() async {
    final fit = await fitArea(context.read<Session>().client);
    if (fit != null && mounted && !_isMoved && _place == null) _map.fitCamera(fit);
  }

  /// [asked] is whether the user wants it, and not just the page that opens.
  Future<void> _locate({required bool asked}) async {
    final device = context.read<Device>();
    final settings = context.read<Settings>();
    setState(() {
      _locating = true;
      _notFound = null;
      _isTapped = false;
    });
    LatLng? found;
    NoPlace? notFound;
    try {
      found = await device.locate();
      settings.lastPlace = found;
    } on NoPlaceException catch (error) {
      notFound = error.reason;
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      _notFound = notFound;
    });
    // The user knows better, and a map that jumps away under the finger is a nuisance.
    if (found == null || _isTapped || (_isMoved && !asked)) return;
    _map.move(found, 17);
    _put(found, isTapped: false);
  }

  void _put(LatLng point, {required bool isTapped}) {
    final place = (point: point, address: null, isTapped: isTapped);
    setState(() => _place = place);
    widget.onChanged(place);
    unawaited(_findAddress(place));
  }

  Future<void> _findAddress(Place place) async {
    final address = await context.read<Device>().addressOf(place.point);
    if (!mounted || address == null || _place != place) return;
    final known = (point: place.point, address: address, isTapped: place.isTapped);
    setState(() => _place = known);
    widget.onChanged(known);
  }

  void _tapped(LatLng point) {
    _isTapped = true;
    _notFound = null;
    // East of the date line, a map goes on with 181.
    final longitude = (point.longitude + 180) % 360 - 180;
    _put(LatLng(point.latitude, longitude), isTapped: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final device = context.read<Device>();
    final settings = context.read<Settings>();
    final texts = context.texts;
    final place = _place;
    final hint = [
      ?_notFound?.message(texts),
      if (place != null && place.isTapped)
        texts.tapToMovePin
      else if (place != null && _notFound == null)
        texts.thisIsWhereYouAre
      else if (place != null)
        texts.tapIfElsewhere
      else if (_locating)
        texts.locating
      else
        texts.tapWhereProblemIs,
    ].join(' ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            // The map catches the finger, so there has to be room beside it to scroll the page.
            height: (MediaQuery.sizeOf(context).height * 0.45).clamp(140, 320),
            // A screen reader finds the map by itself, and not together with the texts below it.
            child: Semantics(
              container: true,
              child: ZoomKeys(
                onZoom: (steps) {
                  _isMoved = true;
                  _map.move(_map.camera.center, _map.camera.zoom + steps);
                },
                child: FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: settings.lastPlace ?? Settings.startPlace,
                    initialZoom: settings.lastPlace == null ? 12 : 16,
                    minZoom: 2,
                    maxZoom: 19,
                    cameraConstraint: const CameraConstraint.containLatitude(),
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                      // The description is what the keyboard is for.
                      keyboardOptions: KeyboardOptions(autofocus: false),
                    ),
                    onMapReady: _ready,
                    onTap: (_, point) => _tapped(point),
                    onPositionChanged: (_, byUser) => _isMoved = _isMoved || byUser,
                  ),
                  children: [
                    const MapTiles(),
                    if (place != null) MarkerLayer(markers: [placePin(context, place.point)]),
                    const MapCredit(),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (widget.error case final error?)
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(error, style: TextStyle(color: theme.colorScheme.error)),
          ),
        if (place != null)
          PlaceLine(
            address: place.address,
            latitude: place.point.latitude,
            longitude: place.point.longitude,
          ),
        Text(hint, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _locating ? null : () => _locate(asked: true),
              icon: const Icon(Icons.my_location),
              label: Text(texts.myLocation),
            ),
            if (_notFound case final reason? when reason != NoPlace.notFound && device.hasSettings)
              OutlinedButton.icon(
                onPressed: () => device.openSettings(reason),
                icon: const Icon(Icons.settings_outlined),
                label: Text(texts.openSettings),
              ),
            // For who can't tap the map, but can move it with the arrow keys.
            OutlinedButton.icon(
              onPressed: () => _tapped(_map.camera.center),
              icon: const Icon(Icons.filter_center_focus),
              label: Text(texts.pinInTheMiddle),
            ),
          ],
        ),
      ],
    );
  }
}
