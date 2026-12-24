import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// The pictures of the map. OpenStreetMap wants to know which app asks, and to be named. Put this
/// below the other layers: it also colors what is missing.
class MapTiles extends StatelessWidget {
  const MapTiles({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'my.edu.tarc.cityfix',
      tileProvider: context.read<TileProvider?>(),
      tileBuilder: Theme.of(context).brightness == Brightness.dark ? darkModeTileBuilder : null,
      // One that failed without a network is asked for again when the user comes back to it.
      evictErrorTileStrategy: EvictErrorTileStrategy.notVisibleRespectMargin,
    ),
  );
}

/// Put this above the other layers of a map.
class MapCredit extends StatelessWidget {
  const MapCredit({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SimpleAttributionLayer(
      backgroundColor: colors.surface.withValues(alpha: 0.8),
      foregroundColor: colors.onSurface,
      builder: (_) => const Text('© OpenStreetMap contributors', style: TextStyle(fontSize: 11)),
    );
  }
}
