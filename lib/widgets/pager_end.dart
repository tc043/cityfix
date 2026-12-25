import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/pager.dart';
import '../texts/texts.dart';
import 'messages.dart';
import 'problem.dart';

/// What stands below the last item of a [Pager]. It loads the next page as soon as it is built,
/// which a list does shortly before it can be seen.
class PagerEnd extends StatelessWidget {
  const PagerEnd(this.pager, {super.key, required this.empty});

  final Pager<Object?> pager;

  /// What to say if there is nothing at all.
  final String empty;

  @override
  Widget build(BuildContext context) {
    final items = pager.items;
    if (items == null) {
      if (pager.error case final error? when !pager.loading) {
        return Problem(error, onRetry: pager.load);
      }
      return const _Spinner();
    }
    if (pager.moreError case final error?) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(describeError(context.texts, error), textAlign: TextAlign.center),
            TextButton(
              onPressed: () => pager.loadMore(again: true),
              child: Text(context.texts.tryAgain),
            ),
          ],
        ),
      );
    }
    if (pager.hasMore) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) unawaited(pager.loadMore());
      });
      return const _Spinner();
    }
    if (items.isNotEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: Text(empty, textAlign: TextAlign.center),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(24),
    child: Center(child: CircularProgressIndicator()),
  );
}
