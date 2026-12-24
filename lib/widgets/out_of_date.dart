import 'package:material_ui/material_ui.dart';

import 'messages.dart';

/// Says that what is below could not be loaded again.
class OutOfDate extends StatelessWidget {
  const OutOfDate(this.error, {super.key, required this.onRetry});

  final Object error;

  /// Null while it loads.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${describeError(error)} What you see here may be out of date.',
              style: TextStyle(color: colors.onTertiaryContainer),
            ),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(foregroundColor: colors.onTertiaryContainer),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
