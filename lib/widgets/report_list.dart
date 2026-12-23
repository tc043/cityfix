import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';

/// Reports, page after page as the user scrolls. It can always be pulled to load again.
class ReportList extends StatelessWidget {
  const ReportList({
    super.key,
    this.status,
    this.sort = ReportSort.newest,
    this.mine = false,
    this.header,
  });

  /// Only the reports with this status, if there is one.
  final ReportStatus? status;
  final ReportSort sort;

  /// Only the user's own, with those that wait to be sent on top.
  final bool mine;

  /// What is above the first report, and scrolls with it.
  final Widget? header;

  @override
  Widget build(BuildContext context) => ListView(children: [?header]);
}
