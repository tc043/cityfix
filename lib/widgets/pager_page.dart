import 'package:material_ui/material_ui.dart';

import '../data/pager.dart';
import 'content_width.dart';
import 'pager_end.dart';
import 'problem.dart';
import 'refresh_button.dart';

/// A page with nothing but a list that can be loaded again.
class PagerPage<T> extends StatelessWidget {
  const PagerPage(
    this.pager, {
    super.key,
    required this.title,
    required this.empty,
    required this.onRefresh,
    required this.itemBuilder,
  });

  final Pager<T> pager;
  final String title;

  /// What to say if there is nothing.
  final String empty;
  final Future<void> Function() onRefresh;
  final Widget Function(T item) itemBuilder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: pager,
    builder: (context, _) {
      final items = pager.items ?? const [];
      final above = [
        if (pager.items != null && pager.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: ProblemLine(pager.error!, onRetry: pager.loading ? null : onRefresh),
          ),
      ];
      return Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: [RefreshButton(onPressed: pager.loading ? null : onRefresh)],
        ),
        body: SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: LayoutBuilder(
              builder: (context, constraints) => ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.symmetric(
                  horizontal: sideSpace(constraints.maxWidth),
                  vertical: 6,
                ),
                itemCount: above.length + items.length + 1,
                itemBuilder: (_, index) {
                  if (index < above.length) return above[index];
                  final number = index - above.length;
                  if (number == items.length) return PagerEnd(pager, empty: empty);
                  final item = items[number];
                  return KeyedSubtree(key: ValueKey(pager.idOf(item)), child: itemBuilder(item));
                },
              ),
            ),
          ),
        ),
      );
    },
  );
}
