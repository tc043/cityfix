import 'package:material_ui/material_ui.dart';

import '../texts/texts.dart';

/// Loads a page again. It is only there on a screen that is wide enough for a computer: with a
/// mouse, nobody thinks of pulling the page down.
class RefreshButton extends StatelessWidget {
  const RefreshButton({super.key, required this.onPressed});

  /// Null while the page loads.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => MediaQuery.sizeOf(context).width < 600
      ? const SizedBox.shrink()
      : IconButton(
          tooltip: context.texts.refresh,
          onPressed: onPressed,
          icon: const Icon(Icons.refresh),
        );
}
