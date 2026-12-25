import 'dart:math';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:material_ui/material_ui.dart';

import '../texts/texts.dart';

enum TrendPeriod {
  week(7),
  month(30),
  year(365);

  const TrendPeriod(this.days);

  final int days;

  String label(AppTexts texts) => switch (this) {
    week => texts.week,
    month => texts.month,
    year => texts.year,
  };
}

/// A bar of the trend: one day, or one month of the year.
class TrendBar {
  const TrendBar({required this.label, required this.name, required this.count});

  /// Under the bar, such as "17 Dec".
  final String label;

  /// In full, such as "Thu 17 Dec 2026".
  final String name;
  final int count;

  /// The bars for the last [days] of a period. The year is summed up by month. It starts and ends
  /// within a month, and the names of these two say so.
  static List<TrendBar> of(AppTexts texts, TrendPeriod period, List<DayCount> days) {
    final language = texts.language;
    if (period != TrendPeriod.year) {
      final short = DateFormat(period == TrendPeriod.week ? 'E d' : 'd MMM', language);
      final long = DateFormat('E d MMM y', language);
      return [
        for (final DayCount(:day, :count) in days)
          TrendBar(label: short.format(day), name: long.format(day), count: count),
      ];
    }
    final months = <List<DayCount>>[];
    for (final day in days) {
      if (months.isEmpty || months.last.last.day.month != day.day.month) months.add([]);
      months.last.add(day);
    }
    return [
      for (final month in months)
        TrendBar(
          label: DateFormat('MMM y', language).format(month.first.day),
          name: _nameOf(month.first.day, month.last.day, language),
          count: month.fold(0, (sum, day) => sum + day.count),
        ),
    ];
  }

  static String _nameOf(DateTime first, DateTime last, String language) {
    final whole = first.day == 1 && last.day == DateTime(last.year, last.month + 1, 0).day;
    final month = DateFormat('MMMM y', language).format(first);
    return whole ? month : '${first.day}–${last.day} $month';
  }
}

/// How many reports there were on each day or in each month. A touch shows the number of a bar.
/// Give it a new key with new bars.
class TrendChart extends StatefulWidget {
  const TrendChart(this.bars, {super.key});

  final List<TrendBar> bars;

  @override
  State<TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<TrendChart> {
  static const _height = 176.0;

  int? _touched;

  void _touch(FlTouchEvent event, BarTouchResponse? response) {
    // The number stays after the finger is gone, which was on top of it.
    final bar = event is FlPointerExitEvent ? null : response?.spot?.touchedBarGroupIndex;
    if (event is! FlPointerExitEvent && !event.isInterestedForInteractions) return;
    if (bar != _touched) setState(() => _touched = bar);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = theme.textTheme.bodySmall!.copyWith(color: colors.onSurfaceVariant);
    final scaler = MediaQuery.textScalerOf(context);
    final bars = widget.bars;
    final most = bars.map((bar) => bar.count).reduce(max);
    final step = _stepFor(most);
    final top = max(1, (most / step).ceil()) * step;
    final numbers = NumberFormat.decimalPattern(context.texts.language);

    final labelSize = _sizeOf(bars.map((bar) => bar.label), style, scaler);
    final sideWidth = _sizeOf([numbers.format(top)], style, scaler).width + 8;
    final bottomHeight = labelSize.height + 8;

    return Semantics(
      container: true,
      label: [for (final bar in bars) '${bar.name}: ${bar.count}'].join(', '),
      excludeSemantics: true,
      child: SizedBox(
        height: _height + bottomHeight,
        child: most == 0
            ? Center(
                child: Text(
                  context.texts.nothingInThisTime,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final slot = (constraints.maxWidth - sideWidth) / bars.length;
                  final every = _everyFor(labelSize.width, slot);
                  return BarChart(
                    BarChartData(
                      minY: 0,
                      maxY: top.toDouble(),
                      alignment: BarChartAlignment.spaceAround,
                      barGroups: [
                        for (final (index, bar) in bars.indexed)
                          BarChartGroupData(
                            x: index,
                            showingTooltipIndicators: [if (index == _touched) 0],
                            barRods: [
                              BarChartRodData(
                                toY: bar.count.toDouble(),
                                width: min(24, slot * 0.7),
                                color: _touched == null || _touched == index
                                    ? colors.primary
                                    : colors.primary.withValues(alpha: 0.5),
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                backDrawRodData: BackgroundBarChartRodData(
                                  show: true,
                                  toY: top.toDouble(),
                                  color: Colors.transparent,
                                ),
                              ),
                            ],
                          ),
                      ],
                      borderData: FlBorderData(
                        border: Border(
                          top: BorderSide(color: colors.outlineVariant),
                          bottom: BorderSide(color: colors.outline),
                        ),
                      ),
                      gridData: FlGridData(
                        drawVerticalLine: false,
                        horizontalInterval: step.toDouble(),
                        getDrawingHorizontalLine: (_) =>
                            FlLine(color: colors.outlineVariant, strokeWidth: 1),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: step.toDouble(),
                            reservedSize: sideWidth,
                            getTitlesWidget: (value, meta) => SideTitleWidget(
                              meta: meta,
                              child: Text(numbers.format(value.round()), style: style),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: bottomHeight,
                            getTitlesWidget: (value, meta) {
                              // Counted from the end, so that today always has its date.
                              final index = value.round();
                              final fits = (index + 0.5) * slot + sideWidth >= labelSize.width / 2;
                              if ((bars.length - 1 - index) % every != 0 || !fits) {
                                return const SizedBox.shrink();
                              }
                              return SideTitleWidget(
                                meta: meta,
                                fitInside: SideTitleFitInsideData.fromTitleMeta(
                                  meta,
                                  enabled: index == bars.length - 1,
                                  distanceFromEdge: 0,
                                ),
                                child: Text(bars[index].label, style: style),
                              );
                            },
                          ),
                        ),
                      ),
                      barTouchData: BarTouchData(
                        // Anywhere above or below a bar will do: it may be thin, or have no height.
                        allowTouchBarBackDraw: true,
                        touchExtraThreshold: EdgeInsets.symmetric(
                          horizontal: slot * 0.15,
                          vertical: bottomHeight,
                        ),
                        handleBuiltInTouches: false,
                        touchCallback: _touch,
                        touchTooltipData: BarTouchTooltipData(
                          fitInsideHorizontally: true,
                          fitInsideVertically: true,
                          maxContentWidth: constraints.maxWidth * 0.8,
                          getTooltipColor: (_) => colors.inverseSurface,
                          getTooltipItem: (_, index, _, _) => BarTooltipItem(
                            numbers.format(bars[index].count),
                            theme.textTheme.titleMedium!.copyWith(color: colors.onInverseSurface),
                            children: [
                              TextSpan(
                                text: '\n${bars[index].name}',
                                style: style.copyWith(color: colors.onInverseSurface),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    duration: Duration.zero,
                  );
                },
              ),
      ),
    );
  }

  /// A round number of reports from one line to the next, with at most four steps.
  static int _stepFor(int most) {
    for (var ten = 1; ; ten *= 10) {
      for (final step in [ten, 2 * ten, 5 * ten]) {
        if (most <= 4 * step) return step;
      }
    }
  }

  /// Every how many bars there is room for a date. The last one moves to the left if it is too wide
  /// for its bar.
  static int _everyFor(double label, double slot) {
    final moved = max<double>(0, (label - slot) / 2);
    return max(1, ((label + moved + 8) / slot).ceil());
  }

  static Size _sizeOf(Iterable<String> texts, TextStyle style, TextScaler scaler) {
    var size = Size.zero;
    for (final text in texts) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      size = Size(max(size.width, painter.width), max(size.height, painter.height));
      painter.dispose();
    }
    return size;
  }
}
