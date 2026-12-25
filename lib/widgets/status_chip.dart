import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';

import '../texts/texts.dart';
import '../theme.dart';

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final ReportStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = statusColors(status, Theme.of(context).brightness);
    return DecoratedBox(
      decoration: BoxDecoration(color: colors.back, borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Text(
          context.texts.status(status),
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: colors.text),
        ),
      ),
    );
  }
}
