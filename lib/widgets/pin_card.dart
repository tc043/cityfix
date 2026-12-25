import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/report_events.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import 'messages.dart';
import 'place.dart';
import 'problem.dart';
import 'report_photo.dart';
import 'status_chip.dart';

/// The reports at a place on the map, one at a time. Gives the one that the user wants to open.
Future<Report?> showPinCard(BuildContext context, List<ReportPin> pins) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => _PinCard(pins),
);

class _PinCard extends StatefulWidget {
  const _PinCard(this.pins);

  final List<ReportPin> pins;

  @override
  State<_PinCard> createState() => _PinCardState();
}

class _PinCardState extends State<_PinCard> {
  int _index = 0;
  Report? _report;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final index = _index;
    try {
      final report = await context.read<Session>().client.report(widget.pins[index].id);
      if (mounted && index == _index) setState(() => _report = report);
    } on Exception catch (error) {
      if (!mounted || index != _index) return;
      if (error is ApiException && error.isLoggedOut) {
        // The login is above it now, and this card would still ask for it afterwards.
        return Navigator.of(context).removeRoute(ModalRoute.of(context)!);
      }
      setState(() => _error = error);
      // It was removed: the pin has to go as well.
      if (error is ApiException) context.read<ReportEvents>().changed();
    }
  }

  void _show(int index) {
    setState(() {
      _index = index;
      _report = null;
      _error = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.pins.length;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (count > 1)
            Row(
              children: [
                IconButton(
                  onPressed: _index == 0 ? null : () => _show(_index - 1),
                  tooltip: context.texts.previousReport,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    context.texts.numberHere(_index + 1, count),
                    textAlign: TextAlign.center,
                  ),
                ),
                IconButton(
                  onPressed: _index == count - 1 ? null : () => _show(_index + 1),
                  tooltip: context.texts.nextReport,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          switch ((_report, _error)) {
            (final report?, _) => _content(report),
            (_, final error?) => Problem(error, onRetry: () => _show(_index)),
            _ => const SizedBox(height: 160, child: Center(child: CircularProgressIndicator())),
          },
        ],
      ),
    );
  }

  Widget _content(Report report) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StatusChip(report.status),
            Text(describeTime(context.texts, report.createdAt), style: theme.textTheme.bodySmall),
          ],
        ),
        Text(
          report.description,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium,
        ),
        PlaceLine.of(report, maxLines: 2),
        if (report.photo case final photo?) ReportPhoto(photo, height: 120),
        FilledButton(
          onPressed: () => Navigator.pop(context, report),
          child: Text(context.texts.openReport),
        ),
      ],
    );
  }
}
