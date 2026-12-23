import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// The pictures of the map. OpenStreetMap wants to know which app asks, and to be named.
class MapTiles extends StatelessWidget {
  const MapTiles({super.key});

  @override
  Widget build(BuildContext context) => TileLayer(
    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    userAgentPackageName: 'my.edu.tarc.cityfix',
    tileProvider: context.read<TileProvider?>(),
  );
}

/// Put this above the other layers of a map.
class MapCredit extends StatelessWidget {
  const MapCredit({super.key});

  @override
  Widget build(BuildContext context) => SimpleAttributionLayer(
    builder: (_) => const Padding(
      padding: EdgeInsets.symmetric(horizontal: 4),
      child: Text('© OpenStreetMap contributors', style: TextStyle(fontSize: 11)),
    ),
  );
}
