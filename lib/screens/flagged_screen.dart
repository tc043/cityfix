import 'dart:async';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notices.dart';
import '../data/pager.dart';
import '../data/report_events.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import '../widgets/ask_why.dart';
import '../widgets/avatar.dart';
import '../widgets/messages.dart';
import '../widgets/pager_page.dart';
import '../widgets/person_link.dart';
import '../widgets/report_photo.dart';
import 'report_screen.dart';

/// What people have reported to the staff, the newest first.
class FlaggedScreen extends StatefulWidget {
  const FlaggedScreen({super.key});

  @override
  State<FlaggedScreen> createState() => _FlaggedScreenState();
}

class _FlaggedScreenState extends State<FlaggedScreen> {
  late final ReportEvents _events;
  late final _pager = Pager<Flagged>(
    ask: (after) => context.read<Session>().client.flagged(after: after),
    idOf: _idOf,
  );

  /// Those that are being deleted or dismissed.
  final _busy = <Object>{};

  static Object _idOf(Flagged flagged) => (flagged.report.id, flagged.comment?.id);

  @override
  void initState() {
    super.initState();
    _events = context.read<ReportEvents>()..addListener(_reportChanged);
    unawaited(_load());
  }

  @override
  void dispose() {
    _events.removeListener(_reportChanged);
    _pager.dispose();
    super.dispose();
  }

  /// A report or a comment may be gone, and then so is what was said about it.
  void _reportChanged() => unawaited(_load());

  Future<void> _load() {
    // The number in the profile has to fit. Without an answer, it comes in a minute.
    context.read<Notices>().refresh().ignore();
    return _pager.load();
  }

  /// Does something after which [flagged] is not in the list any more, unless it gives false.
  Future<void> _settle(Flagged flagged, Future<bool> Function(Session session) act) async {
    final id = _idOf(flagged);
    final session = context.read<Session>();
    setState(() => _busy.add(id));
    var done = false;
    Object? failure;
    try {
      // Its client is a new one if the user has to log in again while a question is open.
      done = await act(session);
    } on ApiException catch (error) {
      // Somebody else was faster.
      done = error.statusCode == 404;
      if (!done) failure = error;
      // The user is no longer one of the staff, and has to see that.
      if (error.statusCode == 403) unawaited(session.refresh());
    } on Exception catch (error) {
      failure = error;
    }
    _busy.remove(id);
    if (mounted) {
      setState(() {});
      if (done) _pager.remove(flagged);
      if (failure != null) {
        showMessage(context, describeError(context.texts, failure), isError: true);
      }
    }
    if (done) _events.changed();
  }

  Future<void> _dismiss(Flagged flagged) => _settle(flagged, (session) async {
    final sure = await confirm(
      context,
      title: context.texts.nothingWrongQuestion,
      text: context.texts.nothingWrongText,
      action: context.texts.nothingWrong,
    );
    if (sure) {
      await session.client.dismissFlags(flagged.report.id, comment: flagged.comment?.id);
    }
    return sure;
  });

  Future<void> _delete(Flagged flagged) => _settle(flagged, (session) {
    final Flagged(:report, :comment) = flagged;
    return askToDelete(
      context,
      title: comment == null ? context.texts.askDeleteReport : context.texts.deleteCommentQuestion,
      text: comment == null ? context.texts.deletesCommentsToo : context.texts.cantBeUndone,
      mine: comment?.mine ?? report.mine,
      delete: (reason) => comment == null
          ? session.client.removeReport(report.id, reason: reason)
          : session.client.removeComment(comment.id, reason: reason),
    );
  });

  @override
  Widget build(BuildContext context) => PagerPage(
    _pager,
    title: context.texts.reportedToStaff,
    empty: context.texts.nothingToLookAt,
    onRefresh: _load,
    itemBuilder: (flagged) {
      final isFree = !_busy.contains(_idOf(flagged));
      return _FlaggedCard(
        flagged,
        onDismiss: isFree ? () => _dismiss(flagged) : null,
        onDelete: isFree ? () => _delete(flagged) : null,
      );
    },
  );
}

class _FlaggedCard extends StatelessWidget {
  const _FlaggedCard(this.flagged, {required this.onDismiss, required this.onDelete});

  final Flagged flagged;

  /// Null while one of them is under way.
  final VoidCallback? onDismiss;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final Flagged(:report, :comment, :reasons, :notes, :at) = flagged;
    final theme = Theme.of(context);
    final gray = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final author = comment?.author ?? report.author;
    Text label(String button) => Text(
      button,
      semanticsLabel: comment == null
          ? context.texts.atReport(button, author.name)
          : context.texts.atComment(button, author.name),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            for (final MapEntry(key: reason, value: count) in reasons.entries)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Icon(Icons.flag, size: 20, color: theme.colorScheme.error),
                  Expanded(child: Text('${context.texts.flagReason(reason)} ($count)')),
                ],
              ),
            for (final note in notes) Text('“$note”'),
            Text(describeTime(context.texts, at), style: gray),
            const Divider(),
            if (comment == null) ...[
              if (report.photo case final photo?) ReportPhoto(photo, height: 160),
              // All of it is on its page.
              Text(
                report.description,
                maxLines: 8,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
            ] else ...[
              Text(
                '${context.texts.commentOnReport} “${report.description}”',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: gray,
              ),
              // On the page of the report, it may be far down.
              Text(comment.text, style: theme.textTheme.titleMedium),
            ],
            PersonLink(
              author,
              child: Row(
                spacing: 8,
                children: [
                  Avatar(author, radius: 12),
                  Expanded(child: Text(author.name, style: gray)),
                ],
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton(onPressed: onDismiss, child: label(context.texts.nothingWrong)),
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    ReportScreen.route(report.id, report: report, atComments: comment != null),
                  ),
                  child: label(context.texts.openReport),
                ),
                TextButton(
                  onPressed: onDelete,
                  style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                  child: label(context.texts.delete),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
