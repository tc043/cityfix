import 'dart:math';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/report_events.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import '../theme.dart';
import '../widgets/problem.dart';
import '../widgets/refresh_button.dart';
import '../widgets/status_mark.dart';
import '../widgets/trend_chart.dart';

/// The numbers and the trend.
class OverviewTab extends StatefulWidget {
  const OverviewTab({super.key});

  @override
  State<OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<OverviewTab> {
  late final ReportEvents _events = context.read();
  Stats? _stats;
  Object? _error;
  bool _loading = false;
  int _asked = 0;
  TrendPeriod _period = TrendPeriod.week;

  @override
  void initState() {
    super.initState();
    _events.addListener(_reportChanged);
    _load();
  }

  @override
  void dispose() {
    _events.removeListener(_reportChanged);
    super.dispose();
  }

  void _reportChanged() {
    if (_events.hasNewStatus) _load();
  }

  /// Always asks for a whole year. Then another period needs no request, and shows at once.
  Future<void> _load() async {
    final asked = ++_asked;
    setState(() => _loading = true);
    try {
      final stats = await context.read<Session>().client.stats(days: TrendPeriod.year.days);
      if (!mounted || asked != _asked) return;
      setState(() {
        _stats = stats;
        _error = null;
        _loading = false;
      });
    } on Exception catch (error) {
      if (!mounted || asked != _asked) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('CityFix'),
      actions: [RefreshButton(onPressed: _loading ? null : _load)],
    ),
    body: switch ((_stats, _error)) {
      (final stats?, final error) => RefreshIndicator(
        onRefresh: _load,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            // The button to report a problem is above the end of the page.
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    if (error != null) ProblemLine(error, onRetry: _loading ? null : _load),
                    if (stats.total == 0) const _Nothing() else ..._numbers(stats, constraints),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      (null, final error?) when !_loading => Problem(error, onRetry: _load),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  List<Widget> _numbers(Stats stats, BoxConstraints constraints) {
    final byStatus = stats.byStatus;
    final spread = _Spread(stats);
    final trend = _Trend(
      stats.days,
      period: _period,
      onPeriod: (period) => setState(() => _period = period),
    );
    return [
      _Tiles([
        (Icons.report, 'Reports', stats.total),
        (
          Icons.pending_actions,
          'Unresolved',
          byStatus[ReportStatus.pending]! + byStatus[ReportStatus.inProgress]!,
        ),
        (Icons.fiber_new, 'Reported in the last 24 hours', stats.reportedLastDay),
        (Icons.task_alt, 'Resolved in the last 24 hours', stats.resolvedLastDay),
      ]),
      if (constraints.maxWidth < 840) ...[
        spread,
        trend,
      ] else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Expanded(flex: 2, child: spread),
            Expanded(flex: 3, child: trend),
          ],
        ),
    ];
  }
}

class _Nothing extends StatelessWidget {
  const _Nothing();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 12),
    child: Column(
      spacing: 16,
      children: [
        Icon(Icons.location_city, size: 64, color: Theme.of(context).colorScheme.primary),
        Text('Nothing is reported yet', style: Theme.of(context).textTheme.titleLarge),
        const Text(
          'Have you seen a hole in the road, or a lamp that is broken? '
          'Be the first to report it, so that it gets fixed.',
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

/// The headline numbers, as many in a row as there is room for.
class _Tiles extends StatelessWidget {
  const _Tiles(this.numbers);

  final List<(IconData, String, int)> numbers;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final tile = MediaQuery.textScalerOf(context).scale(150);
      final columns = switch (constraints.maxWidth / tile) {
        >= 4 => 4,
        >= 2 => 2,
        _ => 1,
      };
      return Column(
        spacing: 12,
        children: [
          for (var first = 0; first < numbers.length; first += columns)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  for (final (icon, label, number) in numbers.skip(first).take(columns))
                    Expanded(child: _tile(context, icon, label, number)),
                ],
              ),
            ),
        ],
      );
    },
  );

  Widget _tile(BuildContext context, IconData icon, String label, int number) {
    final theme = Theme.of(context);
    return _Card(
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                // The numbers of a row are in line, however long the words are.
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: 4,
                children: [
                  Text(label, style: theme.textTheme.bodyMedium),
                  Text(
                    NumberFormat.decimalPattern().format(number),
                    style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

/// How many reports have which status.
class _Spread extends StatelessWidget {
  const _Spread(this.stats);

  final Stats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final found = [
      for (final MapEntry(:key, :value) in stats.byStatus.entries)
        if (value > 0) (key, value),
    ];
    return _Card(
      title: 'By status',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          // The list below says the same in words and numbers.
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Row(
                spacing: 2,
                children: [
                  for (final (status, count) in found)
                    Expanded(
                      flex: count,
                      child: ColoredBox(
                        color: statusColors(status, theme.brightness).back,
                        child: const SizedBox(height: 12),
                      ),
                    ),
                ],
              ),
            ),
          ),
          for (final MapEntry(key: status, value: count) in stats.byStatus.entries.where(
            (entry) => entry.key != ReportStatus.other || entry.value > 0,
          ))
            MergeSemantics(
              child: Row(
                spacing: 12,
                children: [
                  StatusMark(status),
                  Expanded(
                    // With large letters, the numbers go below the name.
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(context.texts.status(status)),
                        Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              NumberFormat.decimalPattern().format(count),
                              style: theme.textTheme.titleMedium,
                            ),
                            SizedBox(
                              width: MediaQuery.textScalerOf(context).scale(48),
                              child: Text(
                                _share(count, stats.total),
                                textAlign: TextAlign.end,
                                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _share(int count, int total) {
    final percent = (100 * count / total).round();
    return percent == 0 && count > 0 ? '<1%' : '$percent%';
  }
}

class _Trend extends StatelessWidget {
  const _Trend(this.days, {required this.period, required this.onPeriod});

  /// Of a whole year.
  final List<DayCount> days;
  final TrendPeriod period;
  final ValueChanged<TrendPeriod> onPeriod;

  @override
  Widget build(BuildContext context) {
    final periods = TrendPeriod.values;
    return _Card(
      title: 'New reports',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SegmentedButton<TrendPeriod>(
                showSelectedIcon: false,
                segments: [
                  for (final period in periods)
                    ButtonSegment(value: period, label: Text(period.label(context.texts))),
                ],
                selected: {period},
                onSelectionChanged: (selected) => onPeriod(selected.single),
              ),
            ),
          ),
          TrendChart(
            TrendBar.of(context.texts, period, _last(period)),
            key: ValueKey((period, days)),
          ),
          // As high as the longest of them, so that the page does not jump.
          IndexedStack(
            index: period.index,
            children: [for (final period in periods) Text(_summary(period))],
          ),
        ],
      ),
    );
  }

  List<DayCount> _last(TrendPeriod period) => days.sublist(max(0, days.length - period.days));

  String _summary(TrendPeriod period) {
    final count = _last(period).fold(0, (sum, day) => sum + day.count);
    final average = count / period.days;
    final perDay = count > 0 && average < 0.05
        ? 'less than 0.1'
        : NumberFormat('#,##0.#').format(average);
    return '${NumberFormat.decimalPattern().format(count)} in ${period.days} days: '
        '$perDay a day on average.'
        '${period == TrendPeriod.year ? ' The first and the last month may not be whole.' : ''}';
  }
}

class _Card extends StatelessWidget {
  const _Card({this.title, required this.child});

  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: title == null
          ? child
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Semantics(
                  container: true,
                  header: true,
                  child: Text(title!, style: Theme.of(context).textTheme.titleMedium),
                ),
                child,
              ],
            ),
    ),
  );
}
