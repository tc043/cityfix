import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../texts/texts.dart';

/// The pictures of the map. OpenStreetMap wants to know which app asks, and to be named. Put this
/// below the other layers: it also names the map for who can't see it, and colors what is missing.
class MapTiles extends StatelessWidget {
  const MapTiles({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.texts.map,
    child: ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: TileLayer(
        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        userAgentPackageName: 'io.github.tc043.cityfix',
        tileProvider: context.read<TileProvider?>(),
        tileBuilder: Theme.of(context).brightness == Brightness.dark ? darkModeTileBuilder : null,
        // One that failed without a network is asked for again when the user comes back to it.
        evictErrorTileStrategy: EvictErrorTileStrategy.notVisibleRespectMargin,
      ),
    ),
  );
}

/// Put this above the other layers of a map. It also shows when the keyboard is on the map.
class MapCredit extends StatelessWidget {
  const MapCredit({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hasKeyboard =
        Focus.of(context).hasPrimaryFocus &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return IgnorePointer(
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: hasKeyboard ? Border.all(color: colors.primary, width: 4) : null,
        ),
        child: SimpleAttributionLayer(
          backgroundColor: colors.surface.withValues(alpha: 0.8),
          foregroundColor: colors.onSurface,
          builder: (_) => Text(context.texts.mapCredit, style: const TextStyle(fontSize: 11)),
        ),
      ),
    );
  }
}

/// Shows all of the area that the server is for. Null if it has none, or does not say.
Future<CameraFit?> fitArea(CityFixClient client) async {
  final Area? area;
  try {
    area = (await client.about()).area;
  } on Exception {
    // Nobody asked.
    return null;
  }
  if (area == null) return null;
  final Area(:south, :west, :north, :east) = area;
  return CameraFit.coordinates(
    // It may lie across the date line.
    coordinates: [LatLng(south, west), LatLng(north, west <= east ? east : east + 360)],
    padding: const EdgeInsets.all(12),
  );
}

/// Lets + and - zoom a map that has the keyboard. The arrow keys move it already.
class ZoomKeys extends StatelessWidget {
  const ZoomKeys({super.key, required this.onZoom, required this.child});

  /// Called with the number of steps to go closer.
  final ValueChanged<double> onZoom;
  final Widget child;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      // On many keyboards, + is above =.
      for (final key in const ['+', '=']) CharacterActivator(key): () => onZoom(1),
      const CharacterActivator('-'): () => onZoom(-1),
    },
    child: child,
  );
}
