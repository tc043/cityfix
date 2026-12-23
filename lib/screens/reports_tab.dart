import 'dart:async';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/session.dart';
import '../widgets/report_list.dart';
import 'report_form_screen.dart';

/// The reports of everyone, to filter and sort.
class ReportsTab extends StatefulWidget {
  const ReportsTab({super.key});

  @override
  State<ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<ReportsTab> {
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
        title: const Text('Reports'),
        actions: [
          PopupMenuButton<ReportSort>(
            icon: const Icon(Icons.sort),
            tooltip: 'Sort',
            onSelected: (sort) => setState(() => _sort = sort),
            itemBuilder: (_) => [
              for (final (sort, words) in const [
                (ReportSort.newest, 'Newest first'),
                (ReportSort.votes, 'Most votes first'),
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
            child: ReportList(status: _status, sort: _sort, header: isLow ? filters : null),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        // The other tabs have a button as well, and only one may fly to the next page.
        heroTag: null,
        isExtended: !isLow,
        tooltip: 'Report a problem',
        onPressed: () => unawaited(
          Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const ReportFormScreen()),
          ),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Report a problem'),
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
        for (final choice in [null, ...ReportStatus.values])
          ChoiceChip(
            label: Text(switch (choice) {
              null => 'All',
              // The server shows only staff those of others.
              ReportStatus.rejected when !isStaff => 'My rejected',
              _ => choice.label,
            }),
            selected: choice == status,
            onSelected: (_) => onChanged(choice),
          ),
      ],
    ),
  );
}
