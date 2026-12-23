import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/session.dart';

/// The photo of a report, as wide as there is room.
class ReportPhoto extends StatelessWidget {
  const ReportPhoto(this.path, {super.key, this.height = 200});

  final String path;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ColoredBox(
        color: colors.surfaceContainerHighest,
        child: Image.network(
          '${context.read<Session>().client.photoUrl(path)}',
          width: double.infinity,
          height: height,
          fit: BoxFit.cover,
          semanticLabel: 'Photo of the problem',
          errorBuilder: (_, _, _) => SizedBox(
            width: double.infinity,
            height: height,
            child: Icon(Icons.broken_image, color: colors.onSurfaceVariant, size: 48),
          ),
        ),
      ),
    );
  }
}
