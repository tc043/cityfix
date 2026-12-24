import 'dart:async';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/local_store.dart';
import '../data/outbox.dart';
import '../data/pager.dart';
import '../data/report_events.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import 'content_width.dart';
import 'pager_end.dart';
import 'problem.dart';
import 'report_card.dart';
import 'waiting_card.dart';

/// Reports, page after page as the user scrolls. It can always be pulled to load again.
class ReportList extends StatefulWidget {
  const ReportList({
    super.key,
    this.status,
    this.sort = ReportSort.newest,
    this.mine = false,
    this.header,
    this.indicator,
  });

  /// Only the reports with this status, if there is one.
  final ReportStatus? status;
  final ReportSort sort;

  /// Only the user's own, with those that wait to be sent on top.
  final bool mine;

  /// What is above the first report, and scrolls with it.
  final Widget? header;

  /// Loads the list again when it is told to show.
  final GlobalKey<RefreshIndicatorState>? indicator;

  @override
  State<ReportList> createState() => _ReportListState();
}

class _ReportListState extends State<ReportList> {
  late final ReportEvents _events;
  late final Pager<Report> _pager = Pager(
    ask: (after) => context.read<Session>().client.reports(
      status: widget.status,
      sort: widget.sort,
      mine: widget.mine,
      after: after,
    ),
    idOf: (report) => report.id,
  );
  final _scroll = ScrollController();

  /// How many the phone keeps: as many as the server gives at once. With more, the next start would
  /// ask for every page that was ever scrolled to.
  static const _keptLength = 20;

  /// Whether what is shown was kept from the last time, and nothing has come yet.
  bool _old = false;

  /// Whether this is the list that the phone keeps, to have something without a network.
  bool get _isKept => !widget.mine && widget.status == null && widget.sort == ReportSort.newest;

  @override
  void initState() {
    super.initState();
    _events = context.read<ReportEvents>()..addListener(_reportChanged);
    _pager.addListener(_changed);
    _start();
  }

  @override
  void didUpdateWidget(ReportList old) {
    super.didUpdateWidget(old);
    if ((widget.status, widget.sort, widget.mine) == (old.status, old.sort, old.mine)) return;
    _pager.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
    _start();
  }

  @override
  void dispose() {
    _events.removeListener(_reportChanged);
    _pager.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _start() {
    final kept = _isKept ? context.read<LocalStore>().seen : const <Report>[];
    _old = kept.isNotEmpty;
    if (_old) _pager.startWith(kept);
    unawaited(_pager.load());
  }

  void _reportChanged() {
    final ReportEvents(:report, :before) = _events;
    if (report == null) return unawaited(_pager.load());
    if (_pager.has(report)) {
      // Also if it has more votes than the one above it now: nothing jumps away under the finger.
      _belongs(report) ? _pager.replace(report) : _pager.remove(report);
    } else if (_belongs(report) && (_pager.loading || (before != null && !_belongs(before)))) {
      unawaited(_pager.load());
    }
  }

  /// Whether the server has it in this list, on whatever page.
  bool _belongs(Report report) =>
      (report.mine || !widget.mine) &&
      (widget.status == null
          ? widget.mine || report.status != ReportStatus.rejected
          : report.status == widget.status);

  void _changed() => setState(() {
    if (_pager.loading || _pager.error != null) return;
    _old = false;
    if (_isKept) context.read<LocalStore>().seen = _pager.items!.take(_keptLength).toList();
  });

  Future<void> _pulled() {
    // The network may be back.
    unawaited(context.read<Outbox>().sendWaiting());
    return _pager.load();
  }

  String get _empty => switch (widget.status) {
    _ when widget.mine => 'You have not reported anything yet.',
    null => 'Nothing has been reported yet.',
    final status => 'No reports are ${context.texts.status(status).toLowerCase()}.',
  };

  @override
  Widget build(BuildContext context) {
    final reports = _pager.items ?? const [];
    // One can be both: the server has it, but its answer got lost.
    final arrived = {for (final report in reports) report.id};
    final outbox = widget.mine ? context.watch<Outbox>() : null;
    final waiting = [
      for (final report in outbox?.waiting ?? const <NewReport>[])
        if (!arrived.contains(report.id)) report,
    ];
    final above = [
      ?widget.header,
      if (_pager.items != null && _pager.error != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: ProblemLine(_pager.error!, onRetry: _pager.loading ? null : _pulled),
        )
      else if (_old)
        const LinearProgressIndicator(),
      for (final report in waiting)
        WaitingCard(report, key: ValueKey(report.id), refused: outbox!.refused[report.id]),
    ];
    return SafeArea(
      top: false,
      bottom: false,
      child: RefreshIndicator(
        key: widget.indicator,
        onRefresh: _pulled,
        child: LayoutBuilder(
          builder: (context, constraints) => ListView.builder(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            // Below, there is room for a floating button.
            padding: EdgeInsets.fromLTRB(
              sideSpace(constraints.maxWidth),
              0,
              sideSpace(constraints.maxWidth),
              88,
            ),
            itemCount: above.length + reports.length + 1,
            itemBuilder: (context, index) {
              if (index < above.length) return above[index];
              final number = index - above.length;
              if (number == reports.length) {
                return PagerEnd(_pager, empty: waiting.isEmpty ? _empty : '');
              }
              return ReportCard(reports[number], key: ValueKey(reports[number].id));
            },
          ),
        ),
      ),
    );
  }
}
