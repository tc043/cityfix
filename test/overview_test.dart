import 'package:cityfix/data/report_events.dart';
import 'package:cityfix/screens/overview_tab.dart';
import 'package:cityfix/texts/english.dart';
import 'package:cityfix/texts/malay.dart';
import 'package:cityfix/widgets/trend_chart.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'support/harness.dart';
import 'support/rows.dart';
import 'support/sizes.dart';
import 'support/slow_server.dart';

/// A time where the user is, whatever the time zone of the computer that runs the tests.
DateTime at(int year, int month, int day, [int hour = 0, int minute = 0, int millisecond = 0]) =>
    DateTime.utc(
      year,
      month,
      day,
      hour,
      minute,
      0,
      millisecond,
    ).subtract(DateTime.now().timeZoneOffset);

/// Tuesday.
final now = at(2026, 3, 10, 14, 30);
DateTime ago({int days = 0, int hours = 0}) => now.subtract(Duration(days: days, hours: hours));

Finder number(String label, String number) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first,
  matching: find.text(number),
);

/// What the chart shows, as a screen reader says it.
String chart(WidgetTester tester) => tester
    .widget<Semantics>(
      find.descendant(of: find.byType(TrendChart), matching: find.byType(Semantics)).first,
    )
    .properties
    .label!;

void changed(WidgetTester tester) =>
    tester.element(find.byType(OverviewTab)).read<ReportEvents>().changed();

void main() {
  setUpAll(loadDates);

  testWidgets('has headings that say no more than what is below them', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await Harness.start(tester, name: 'Ann');
    addReport(app.server);
    changed(tester);
    await app.settle();
    for (final title in ['By status', 'New reports']) {
      expect(tester.getSemantics(find.text(title)), isSemantics(label: title, isHeader: true));
    }
    semantics.dispose();
  });

  testWidgets('counts what there is', (tester) async {
    final server = TestServer(now: () => now);
    await server.join('Ben');
    addReport(server, at: ago(hours: 23));
    addReport(server, at: ago(hours: 25));
    addReport(server, status: ReportStatus.inProgress, at: ago(days: 3));
    addReport(server, status: ReportStatus.rejected, at: ago(days: 400));
    // What counts is when it was resolved, not when it was reported.
    addReport(server, status: ReportStatus.resolved, at: ago(days: 40), resolvedAt: ago(hours: 2));
    addReport(server, status: ReportStatus.resolved, at: ago(days: 5), resolvedAt: ago(hours: 23));
    addReport(server, status: ReportStatus.resolved, at: ago(days: 2), resolvedAt: ago(hours: 25));
    await Harness.start(tester, name: 'Ann', server: server);

    expect(number('Reports', '7'), findsOneWidget);
    expect(number('Unresolved', '3'), findsOneWidget, reason: 'a rejected one is not unresolved');
    expect(number('Reported in the last 24 hours', '1'), findsOneWidget);
    expect(number('Resolved in the last 24 hours', '2'), findsOneWidget);
    for (final (status, count, share) in [
      ('Pending', '2', '29%'),
      ('In progress', '1', '14%'),
      ('Resolved', '3', '43%'),
      ('Rejected', '1', '14%'),
    ]) {
      expect(number(status, count), findsOneWidget);
      expect(number(status, share), findsOneWidget);
    }
  });

  testWidgets('a day starts at midnight where the user is', (tester) async {
    final server = TestServer(now: () => now);
    await server.join('Ben');
    addReport(server, at: at(2026, 3, 10));
    addReport(server, at: at(2026, 3, 10, 14, 29));
    addReport(server, at: at(2026, 3, 10).subtract(const Duration(milliseconds: 1)));
    addReport(server, at: at(2026, 3, 4));
    addReport(server, at: at(2026, 3, 4).subtract(const Duration(milliseconds: 1)));
    await Harness.start(tester, name: 'Ann', server: server);

    expect(
      chart(tester),
      'Wed 4 Mar 2026: 1, Thu 5 Mar 2026: 0, Fri 6 Mar 2026: 0, Sat 7 Mar 2026: 0, '
      'Sun 8 Mar 2026: 0, Mon 9 Mar 2026: 1, Tue 10 Mar 2026: 2',
    );
    expect(find.text('4 in 7 days: 0.6 a day on average.'), findsOneWidget);
    expect(find.text('Tue 10'), findsOneWidget);
  });

  testWidgets('shows a month, and a year summed up by month', (tester) async {
    final server = TestServer(now: () => now);
    await server.join('Ben');
    addReport(server, at: at(2026, 3, 10, 1));
    addReport(server, at: at(2026, 2, 9));
    addReport(server, at: at(2026, 2, 8, 23, 59));
    addReport(server, at: at(2025, 12, 31, 23, 59));
    addReport(server, at: at(2025, 12, 1));
    addReport(server, at: at(2025, 3, 11));
    addReport(server, at: at(2025, 3, 10, 23, 59));
    final app = await Harness.start(tester, name: 'Ann', server: server);

    await app.tap('Month');
    expect(chart(tester).split(', '), hasLength(30));
    expect(chart(tester), startsWith('Mon 9 Feb 2026: 1, Tue 10 Feb 2026: 0'));
    expect(find.text('2 in 30 days: 0.1 a day on average.'), findsOneWidget);
    expect(find.text('10 Mar'), findsOneWidget);

    await app.tap('Year');
    final months = chart(tester).split(', ');
    expect(months, hasLength(13));
    expect(months.first, '11–31 March 2025: 1');
    expect(months, containsAll(['December 2025: 2', 'January 2026: 0', 'February 2026: 2']));
    expect(months.last, '1–10 March 2026: 1');
    expect(find.textContaining('6 in 365 days: less than 0.1 a day'), findsOneWidget);
    expect(find.text('Mar 2026'), findsOneWidget);
  });

  testWidgets('another period needs no request, and nothing jumps', (tester) async {
    final server = TestServer(now: () => now);
    await server.join('Ben');
    addReport(server, at: ago(days: 10));
    final app = await Harness.start(tester, name: 'Ann', server: server);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -2000));
    await app.settle();
    List<Object> look() => [
      tester.getRect(find.text('New reports')),
      tester.getSize(find.byType(TrendChart)),
      tester.getRect(find.ancestor(of: find.text('New reports'), matching: find.byType(Card))),
    ];
    final before = look();
    expect(find.text('Nobody reported anything in this time.'), findsOneWidget);
    for (final period in ['Month', 'Year', 'Week']) {
      await app.tap(period);
      expect(look(), before, reason: period);
    }
    expect(server.requests['GET /api/stats'], 1);
  });

  testWidgets('shows the number of a bar that is touched', (tester) async {
    final server = TestServer(now: () => now);
    await server.join('Ben');
    addReport(server, at: now);
    final app = await Harness.start(tester, name: 'Ann', server: server);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -2000));
    await app.settle();
    List<int> shown() => [
      for (final bar in tester.widget<BarChart>(find.byType(BarChart)).data.barGroups)
        if (bar.showingTooltipIndicators.isNotEmpty) bar.x,
    ];
    expect(shown(), isEmpty);
    // The first bar has no height. Its place does.
    final chart = tester.getRect(find.byType(BarChart));
    await tester.tapAt(Offset(tester.getCenter(find.text('Wed 4')).dx, chart.top + 40));
    await app.settle();
    expect(shown(), [0]);
    await tester.tapAt(Offset(tester.getCenter(find.text('Tue 10')).dx, chart.top + 40));
    await app.settle();
    expect(shown(), [6]);
  });

  testWidgets('the chart does not hold the page', (tester) async {
    final server = TestServer(now: () => now);
    await server.join('Ben');
    addReport(server, at: now);
    final app = await Harness.start(tester, name: 'Ann', server: server);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -2000));
    await app.settle();
    final before = tester.getTopLeft(find.byType(BarChart)).dy;
    await tester.drag(find.byType(BarChart), const Offset(0, 100));
    await app.settle();
    expect(tester.getTopLeft(find.byType(BarChart)).dy, greaterThan(before + 50));
  });

  testWidgets('loads again when a report changed, and when pulled', (tester) async {
    final app = await Harness.start(tester, name: 'Ann');
    addReport(app.server);
    changed(tester);
    await app.settle();
    expect(number('Reports', '1'), findsOneWidget);

    addReport(app.server);
    await tester.fling(find.text('By status'), const Offset(0, 400), 1000);
    await app.settle();
    expect(number('Reports', '2'), findsOneWidget);
  });

  testWidgets('a late answer does not win over a newer one', (tester) async {
    final server = SlowServer();
    await server.join('Ben');
    addReport(server);
    final app = await Harness.start(tester, name: 'Ann', server: server);
    server.slow.add('/api/stats');
    addReport(server);
    changed(tester);
    await app.settle();
    addReport(server);
    changed(tester);
    await app.settle();
    expect(server.waiting, hasLength(2));

    server.waiting[1].complete();
    await app.settle();
    expect(number('Reports', '3'), findsOneWidget);
    server.waiting[0].complete();
    await app.settle();
    expect(number('Reports', '3'), findsOneWidget);
  });

  testWidgets('says when there is no network, and goes on when there is', (tester) async {
    final app = await Harness.start(tester, name: 'Ann', offline: true);
    addReport(app.server);
    expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
    app.server.offline = false;
    await app.tap('Try again');
    expect(find.textContaining("Can't reach CityFix"), findsNothing);
    expect(number('Reports', '1'), findsOneWidget);

    // What is known stays.
    app.server.offline = true;
    changed(tester);
    await app.settle();
    expect(find.textContaining("Can't reach CityFix"), findsOneWidget);
    expect(number('Reports', '1'), findsOneWidget);
    app.server.offline = false;
    await app.tap('Try again');
    expect(find.textContaining("Can't reach CityFix"), findsNothing);
  });

  testWidgets('has a kind word when there is nothing yet', (tester) async {
    await Harness.start(tester, name: 'Ann');
    expect(find.text('Nothing is reported yet'), findsOneWidget);
    expect(find.text('Report a problem'), findsOneWidget);
    expect(find.text('By status'), findsNothing);
  });

  testAllSizes('fits', (tester, size, theme) async {
    final app = await Harness.start(tester, name: 'Ann', size: size, theme: theme);
    final page = find.byType(SingleChildScrollView).first;
    Future<void> toTheEnd() async {
      await tester.drag(page, const Offset(0, -3000));
      await app.settle();
    }

    expect(find.text('Nothing is reported yet'), findsOneWidget);
    await toTheEnd();
    for (var i = 0; i < 120; i++) {
      addReport(app.server, at: DateTime.now().subtract(Duration(days: i * 3 % 365, minutes: 1)));
    }
    app.server.offline = true;
    changed(tester);
    await app.settle();
    app.server.offline = false;
    changed(tester);
    await app.settle();
    for (final period in ['Week', 'Month', 'Year']) {
      await app.tap(period);
      await toTheEnd();
      expect(find.byType(BarChart), findsOneWidget);
      // The dates do not cover each other.
      final dates = [
        for (final date in tester.widgetList<Text>(
          find.descendant(of: find.byType(BarChart), matching: find.byType(Text)),
        ))
          if (date.data!.contains(' ')) tester.getRect(find.text(date.data!).last),
      ]..sort((a, b) => a.left.compareTo(b.left));
      expect(dates, isNotEmpty);
      final chart = tester.getRect(find.byType(BarChart));
      for (var i = 0; i < dates.length; i++) {
        expect(dates[i].right, lessThan((i + 1 < dates.length ? dates[i + 1].left : size.width)));
        expect(dates[i].right, lessThanOrEqualTo(chart.right + 1));
      }
    }
  });

  testWidgets('fits a very small screen with very large letters', (tester) async {
    final server = TestServer();
    await server.join('Ben');
    for (var i = 0; i < 12; i++) {
      addReport(server, status: ReportStatus.inProgress);
    }
    final app = await Harness.start(
      tester,
      name: 'Ann',
      server: server,
      size: const Size(280, 560),
      textScale: 3.2,
    );
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -9000));
    await app.settle();
    final count = find.descendant(
      of: find.ancestor(of: find.text('In progress'), matching: find.byType(Wrap)),
      matching: find.text('12'),
    );
    expect(
      tester.renderObject<RenderParagraph>(count).size.height,
      lessThan(100),
      reason: 'a line',
    );
    final button = tester.getRect(find.byType(FloatingActionButton));
    expect(button.left, greaterThanOrEqualTo(0));
  });

  test('the bars have their names in Malay', () {
    final days = [for (var d = 0; d < 365; d++) DayCount(DateTime(2025, 3, 11 + d), 1)];
    TrendBar last(TrendPeriod period) => TrendBar.of(const MalayAppTexts(), period, days).last;
    expect(last(TrendPeriod.week).label, 'Sel 10');
    expect(last(TrendPeriod.month).label, '10 Mac');
    expect(last(TrendPeriod.month).name, 'Sel 10 Mac 2026');
    expect(last(TrendPeriod.year).name, '1–10 Mac 2026');
  });

  test('a year may start on the first of a month', () {
    final days = [for (var d = 0; d < 365; d++) DayCount(DateTime(2025, 1, 1 + d), 1)];
    final bars = TrendBar.of(const EnglishAppTexts(), TrendPeriod.year, days);
    expect(bars, hasLength(12));
    expect(bars.first.name, 'January 2025');
    expect(bars.first.count, 31);
    expect(bars.last.name, 'December 2025');
  });
}
