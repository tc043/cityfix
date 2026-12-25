import 'dart:async';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/pager.dart';
import '../data/report_events.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import '../widgets/ask_why.dart';
import '../widgets/avatar.dart';
import '../widgets/comments.dart';
import '../widgets/forms.dart';
import '../widgets/messages.dart';
import '../widgets/more_menu.dart';
import '../widgets/person_link.dart';
import '../widgets/place.dart';
import '../widgets/problem.dart';
import '../widgets/refresh_button.dart';
import '../widgets/report_photo.dart';
import '../widgets/status_chip.dart';
import '../widgets/status_history.dart';
import '../widgets/vote_button.dart';

/// One report with its map, status, votes and comments.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.id, this.report, this.atComments = false});

  final String id;

  /// The report, if it is loaded already. It is shown until the server has answered.
  final Report? report;

  /// Whether to scroll to the comments at first.
  final bool atComments;

  static String _addressOf(String id) => '/report/$id';

  /// Leads to the page of a report. Its name is the address that a browser shows.
  static Route<void> route(String id, {Report? report, bool atComments = false}) =>
      MaterialPageRoute(
        settings: RouteSettings(name: _addressOf(id)),
        builder: (_) => ReportScreen(id: id, report: report, atComments: atComments),
      );

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  late final ReportEvents _events;
  late final Pager<Comment> _comments = Pager(
    ask: (after) => _client.comments(widget.id, after: after),
    idOf: (comment) => comment.id,
  );
  late Report? _report = widget.report;
  Object? _error;
  bool _loading = false;

  /// Goes up with every question, so that a late answer to an earlier one is known as such.
  int _question = 0;

  /// Whether the status is being changed, the report deleted or somebody blocked.
  bool _busy = false;
  bool _gone = false;

  Session get _session => context.read();
  CityFixClient get _client => _session.client;

  @override
  void initState() {
    super.initState();
    _events = context.read<ReportEvents>()..addListener(_reportChanged);
    unawaited(_loadAll());
  }

  @override
  void dispose() {
    _events.removeListener(_reportChanged);
    _comments.dispose();
    super.dispose();
  }

  void _reportChanged() {
    if (_gone) return;
    final report = _events.report;
    if (report == null) return unawaited(_loadAll());
    if (report.id != widget.id) return;
    setState(() => _report = report);
    // What is on its way may not know of this change yet.
    if (_loading) unawaited(_load());
  }

  /// The comments too, so that they fit the number above them.
  Future<void> _loadAll() => Future.wait([_load(), _comments.load()]);

  Future<void> _load() async {
    final question = ++_question;
    setState(() => _loading = true);
    Report? report;
    Object? failure;
    try {
      report = await _client.report(widget.id);
    } on Exception catch (error) {
      failure = error;
    }
    if (!mounted || _gone || question != _question) return;
    if (_isGone(failure)) return _leave(describeError(context.texts, failure!));
    final before = _report;
    setState(() {
      _loading = false;
      _report = report ?? before;
      _error = failure;
    });
    // The lists may still show it as it was.
    if (report != null && _inLists(report) != _inLists(before)) _events.changed(report, before);
  }

  /// What the lists show of a report. They never have its [Report.changes].
  static String _inLists(Report? report) => '${report?.toJson()?..remove('changes')}';

  static bool _isGone(Object? error) => error is ApiException && error.statusCode == 404;

  /// Goes back, since there is no such report any more.
  void _leave(String message) {
    // Then the login is above this page. After it, the page loads again, and gets here once more.
    if (_session.account == null) return;
    _gone = true;
    showMessage(context, message);
    closePage(context);
    _events.changed();
  }

  /// Does one thing at a time that changes the report.
  Future<void> _change(Future<void> Function() change) async {
    setState(() => _busy = true);
    try {
      await change();
    } on Exception catch (error) {
      if (!mounted || _gone) return;
      if (_isGone(error)) return _leave(describeError(context.texts, error));
      // The user is no longer one of the staff, and has to see that.
      if (error is ApiException && error.statusCode == 403) unawaited(_session.refresh());
      showMessage(context, describeError(context.texts, error), isError: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setStatus(ReportStatus status) => _change(() async {
    // Its client is a new one if the user has to log in again while the question is open.
    final session = _session;
    final isRejected = status == ReportStatus.rejected;
    await askWhy(
      context,
      title: context.texts.changeStatus,
      about: [
        StatusChip(status),
        Text(isRejected ? context.texts.everyoneReadsReason : context.texts.everyoneReadsNote),
      ],
      action: context.texts.save,
      needed: isRejected,
      send: (note, {required option}) async {
        final before = _report;
        final report = await session.client.setStatus(widget.id, status, note: note);
        // If it may have changed meanwhile, the answer can be older than that.
        _events.changed(mounted && identical(_report, before) ? report : null, before);
      },
    );
  });

  /// The app for browsers is on the same server.
  Future<void> _copyLink() async {
    final link = '${_session.server.resolve('/#${ReportScreen._addressOf(widget.id)}')}';
    try {
      await Clipboard.setData(ClipboardData(text: link));
      if (mounted) showMessage(context, context.texts.linkCopied);
    } on Exception {
      // A browser only lets pages do this that came with https.
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(context.texts.copyLink),
          // In browsers, a screen reader finds the text only in the label.
          content: Semantics(label: link, child: SelectableText(link)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(context.texts.close)),
          ],
        ),
      );
    }
  }

  Future<void> _delete(Report report) => _change(() async {
    final session = _session;
    final done = await askToDelete(
      context,
      title: context.texts.askDeleteReport,
      text: context.texts.deletesCommentsToo,
      mine: report.mine,
      delete: (reason) => session.client.removeReport(widget.id, reason: reason),
    );
    if (!done) return;
    if (mounted) {
      _leave(context.texts.reportDeleted);
    } else {
      _events.changed();
    }
  });

  /// Then a report of theirs closes, and any other one loads again without their comments.
  Future<void> _block(Person person) async {
    final sure = await confirm(
      context,
      title: context.texts.askBlock(person.name),
      text: context.texts.blockingMeans,
      action: context.texts.block,
    );
    if (!sure || !mounted) return;
    final done = context.texts.isBlocked(person.name);
    await _change(() async {
      await setBlocked(context, person, on: true);
      if (mounted && person.id == _report?.author.id) return _leave(done);
      if (mounted) showMessage(context, done);
      _events.changed();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isStaff = context.select((Session session) => session.account?.role.isStaff ?? false);
    final report = _report;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.texts.report),
        actions: [
          RefreshButton(onPressed: _loading ? null : _loadAll),
          if (report != null)
            IconButton(
              tooltip: context.texts.copyLink,
              onPressed: _copyLink,
              icon: const Icon(Icons.link),
            ),
          if (report != null && (report.mine || isStaff))
            IconButton(
              tooltip: context.texts.deleteReport,
              onPressed: _busy ? null : () => _delete(report),
              icon: const Icon(Icons.delete_outline),
            ),
          if (report != null && !report.mine) MoreMenu(report, onBlock: _busy ? null : _block),
        ],
      ),
      body: report != null
          ? Comments(
              _comments,
              report: report,
              onRefresh: _loadAll,
              startHere: widget.atComments,
              onBlock: _busy ? null : _block,
              header: _buildDetails(report, isStaff: isStaff),
            )
          : _error != null && !_loading
          ? SingleChildScrollView(child: Problem(_error!, onRetry: _loadAll))
          : const Center(child: CircularProgressIndicator()),
    );
  }

  Widget _buildDetails(Report report, {required bool isStaff}) {
    final theme = Theme.of(context);
    final gray = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final changes = report.changes ?? const [];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          if (_error != null) ProblemLine(_error!, onRetry: _loading ? null : _loadAll),
          if (report.photo case final photo?) _buildPhoto(photo),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusChip(report.status),
              // A list knows only this, and there was no history in the first version.
              if (report.resolvedAt case final time? when changes.isEmpty)
                Text(context.texts.resolvedOn(fullTime(context.texts, time)), style: gray),
              if (isStaff) _StatusMenu(report.status, onChosen: _busy ? null : _setStatus),
            ],
          ),
          if (changes.isNotEmpty) StatusHistory(changes),
          Text(report.description, style: theme.textTheme.bodyLarge),
          PersonLink(
            report.author,
            child: Row(
              spacing: 12,
              children: [
                Avatar(report.author),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(report.author.name, style: theme.textTheme.titleSmall),
                      Text(fullTime(context.texts, report.createdAt), style: gray),
                    ],
                  ),
                ),
              ],
            ),
          ),
          PlaceLine.of(report),
          SmallMap(LatLng(report.latitude, report.longitude)),
          VoteButton(report, long: true),
        ],
      ),
    );
  }

  Widget _buildPhoto(String photo) => Stack(
    children: [
      ReportPhoto(photo, height: 240),
      Positioned.fill(
        child: Semantics(
          button: true,
          label: context.texts.openPhoto,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => unawaited(
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => PhotoScreen(photo)),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

/// Lets staff choose another status.
class _StatusMenu extends StatelessWidget {
  const _StatusMenu(this.status, {required this.onChosen});

  final ReportStatus status;

  /// Null while a change is on its way.
  final ValueChanged<ReportStatus>? onChosen;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final choice in ReportStatus.known)
        MenuItemButton(
          leadingIcon: Icon(
            choice == status ? Icons.radio_button_checked : Icons.radio_button_unchecked,
          ),
          onPressed: onChosen == null || choice == status ? null : () => onChosen!(choice),
          child: Text(context.texts.status(choice)),
        ),
    ],
    builder: (context, menu, _) => OutlinedButton.icon(
      onPressed: onChosen == null ? null : () => menu.isOpen ? menu.close() : menu.open(),
      icon: const Icon(Icons.edit_outlined),
      label: Text(context.texts.changeStatus),
    ),
  );
}
