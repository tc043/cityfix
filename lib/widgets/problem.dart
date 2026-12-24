import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';

import '../texts/texts.dart';
import 'messages.dart';

/// What a page shows when it could not load.
class Problem extends StatelessWidget {
  const Problem(this.error, {super.key, required this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          Icon(_icon(error), size: 48, color: Theme.of(context).colorScheme.outline),
          Text(describeError(context.texts, error), textAlign: TextAlign.center),
          FilledButton.tonal(onPressed: onRetry, child: Text(context.texts.tryAgain)),
        ],
      ),
    ),
  );
}

/// The same in a line, for a page that still shows what it had before.
class ProblemLine extends StatelessWidget {
  const ProblemLine(this.error, {super.key, required this.onRetry});

  final Object error;

  /// Null while it tries already.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          child: Row(
            children: [
              Icon(_icon(error), color: colors.onErrorContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${describeError(context.texts, error)} ${context.texts.mayBeOutOfDate}',
                  style: TextStyle(color: colors.onErrorContainer),
                ),
              ),
              // Large letters leave no room for the words next to the text.
              if (MediaQuery.textScalerOf(context).scale(1) > 1.3)
                IconButton(
                  onPressed: onRetry,
                  tooltip: context.texts.tryAgain,
                  color: colors.onErrorContainer,
                  icon: const Icon(Icons.refresh),
                )
              else
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(foregroundColor: colors.onErrorContainer),
                  child: Text(context.texts.tryAgain),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

IconData _icon(Object error) => switch (error) {
  OfflineException() => Icons.cloud_off,
  // The app or the server is too old.
  MismatchException() || ApiException(statusCode: 426) => Icons.system_update_alt,
  _ => Icons.error_outline,
};
