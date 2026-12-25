import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/session.dart';
import '../texts/texts.dart';
import '../widgets/refresh_button.dart';
import '../widgets/report_list.dart';

/// The reports of everyone, to filter and sort.
class ReportsTab extends StatefulWidget {
  const ReportsTab({super.key});

  @override
  State<ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<ReportsTab> {
  final _indicator = GlobalKey<RefreshIndicatorState>();
  ReportStatus? _status;
  ReportSort _sort = ReportSort.newest;

  @override
  Widget build(BuildContext context) {
    final isStaff = context.select((Session session) => session.account?.role.isStaff ?? false);
    final filters = _Filters(
      status: _status,
      isStaff: isStaff,
      onChanged: (status) => setState(() => _status = status),
    );
    // A phone on its side has no room for a row that stays.
    final isLow = MediaQuery.sizeOf(context).height < 480;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.texts.reports),
        actions: [
          RefreshButton(onPressed: () => _indicator.currentState?.show()),
          PopupMenuButton<ReportSort>(
            icon: const Icon(Icons.sort),
            tooltip: context.texts.sort,
            onSelected: (sort) => setState(() => _sort = sort),
            itemBuilder: (_) => [
              for (final (sort, words) in [
                (ReportSort.newest, context.texts.newestFirst),
                (ReportSort.votes, context.texts.mostVotesFirst),
              ])
                CheckedPopupMenuItem(value: sort, checked: sort == _sort, child: Text(words)),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (!isLow) filters,
          Expanded(
            child: ReportList(
              indicator: _indicator,
              status: _status,
              sort: _sort,
              header: isLow ? filters : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters({required this.status, required this.isStaff, required this.onChanged});

  final ReportStatus? status;
  final bool isStaff;
  final ValueChanged<ReportStatus?> onChanged;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Row(
      spacing: 8,
      children: [
        for (final choice in [null, ...ReportStatus.known])
          ChoiceChip(
            label: Text(switch (choice) {
              null => context.texts.allReports,
              // The server shows only staff those of others.
              ReportStatus.rejected when !isStaff => context.texts.myRejected,
              _ => context.texts.status(choice),
            }),
            selected: choice == status,
            onSelected: (_) => onChanged(choice),
          ),
      ],
    ),
  );
}
