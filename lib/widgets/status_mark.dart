import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

IconData statusIcon(ReportStatus status) => switch (status) {
  ReportStatus.pending => Icons.schedule,
  ReportStatus.inProgress => Icons.construction,
  ReportStatus.resolved => Icons.check,
  ReportStatus.rejected => Icons.close,
  ReportStatus.other => Icons.question_mark,
};

/// A round sign for a status. Its icon says the same as its color. Write the name next to it, or
/// say it with [Semantics].
class StatusMark extends StatelessWidget {
  const StatusMark(this.status, {super.key, this.size = 24});

  final ReportStatus status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = statusColors(status, Theme.of(context).brightness);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: colors.back, shape: BoxShape.circle),
      child: Icon(statusIcon(status), size: size * 0.62, color: colors.text),
    );
  }
}
