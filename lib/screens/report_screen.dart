import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';

/// One report with its map, status, votes and comments.
class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key, required this.id, this.report});

  final String id;

  /// The report, if it is loaded already.
  final Report? report;

  @override
  Widget build(BuildContext context) => const Placeholder();
}
