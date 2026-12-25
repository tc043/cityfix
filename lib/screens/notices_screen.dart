import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notices.dart';
import '../texts/texts.dart';
import '../widgets/messages.dart';
import '../widgets/problem.dart';
import '../widgets/refresh_button.dart';
import '../widgets/status_mark.dart';
import 'report_screen.dart';

/// What happened to what the user wrote.
class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key});

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  late final Notices _notices = context.read();

  /// Those that were not read when the page showed them first. They stay marked until it closes.
  final _new = <int>{};
  Object? _error;
  bool _loading = false;
  bool _marking = false;

  @override
  void initState() {
    super.initState();
    _notices.addListener(_changed);
    _remember();
    _load();
  }

  @override
  void dispose() {
    _notices.removeListener(_changed);
    super.dispose();
  }

  void _remember() => _new.addAll([
    for (final notice in _notices.notices ?? const <Notice>[])
      if (!notice.read) notice.id,
  ]);

  void _changed() {
    setState(() {
      _remember();
      // They also come by themselves, when the network or the user is back.
      if (_notices.notices != null) _error = null;
    });
    _markRead();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    Object? problem;
    try {
      await _notices.refresh();
    } on Exception catch (error) {
      problem = error;
    }
    if (!mounted) return;
    setState(() {
      _error = problem;
      _loading = false;
    });
  }

  Future<void> _markRead() async {
    if (_marking) return;
    _marking = true;
    try {
      await _notices.markRead();
    } on Exception {
      // They count as new until the next time.
    } finally {
      _marking = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.texts.notices),
      actions: [RefreshButton(onPressed: _loading ? null : _load)],
    ),
    body: SafeArea(
      top: false,
      child: switch ((_notices.notices, _error)) {
        (final notices?, final error) => RefreshIndicator(
          onRefresh: _load,
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: notices.length + 1,
            separatorBuilder: (_, index) =>
                index == 0 ? const SizedBox.shrink() : const Divider(height: 1),
            itemBuilder: (_, index) => Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: index == 0
                    ? _Top(error: error, isEmpty: notices.isEmpty, onRetry: _loading ? null : _load)
                    : _NoticeTile(notices[index - 1], isNew: _new.contains(notices[index - 1].id)),
              ),
            ),
          ),
        ),
        (null, final error?) when !_loading => Problem(error, onRetry: _load),
        _ => const Center(child: CircularProgressIndicator()),
      },
    ),
  );
}

/// What stands above the notices.
class _Top extends StatelessWidget {
  const _Top({required this.error, required this.isEmpty, required this.onRetry});

  final Object? error;
  final bool isEmpty;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (error case final error?) ProblemLine(error, onRetry: onRetry),
          Text(
            context.texts.noticesOnlyWhileOpen,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          if (isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Column(
                spacing: 16,
                children: [
                  Icon(Icons.notifications_none, size: 48, color: theme.colorScheme.outline),
                  Text(context.texts.noNoticesYet, textAlign: TextAlign.center),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _NoticeTile extends StatelessWidget {
  const _NoticeTile(this.notice, {required this.isNew});

  final Notice notice;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final about = '“${notice.text}”';
    final status = notice.status;
    return ListTile(
      tileColor: isNew ? colors.secondaryContainer.withValues(alpha: 0.4) : null,
      leading: status == null
          ? CircleAvatar(
              radius: 16,
              backgroundColor: colors.secondaryContainer,
              child: Icon(
                switch (notice.kind) {
                  NoticeKind.comment => Icons.comment,
                  NoticeKind.reportRemoved || NoticeKind.commentRemoved => Icons.delete,
                  NoticeKind.status || NoticeKind.other => Icons.notifications,
                },
                size: 18,
                color: colors.onSecondaryContainer,
              ),
            )
          : StatusMark(status, size: 32),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            switch (notice.kind) {
              NoticeKind.status when status != null => context.texts.yourReportIsNow(status),
              NoticeKind.comment => context.texts.commentedOnYourReport(notice.commentBy),
              NoticeKind.reportRemoved => context.texts.staffDeletedReport,
              NoticeKind.commentRemoved => context.texts.staffDeletedComment,
              NoticeKind.status || NoticeKind.other => context.texts.newsAboutYours,
            },
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: isNew ? FontWeight.bold : null),
          ),
          Text(
            about,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
          ),
          // All of it: there may be no page where one could read the rest.
          if (notice.note case final note?)
            Text(context.texts.staffSay(note), style: theme.textTheme.bodyMedium),
        ],
      ),
      subtitle: Text(
        [
          if (isNew) context.texts.newNotice,
          describeTime(context.texts, notice.createdAt),
        ].join(' · '),
      ),
      onTap: switch (notice.reportId) {
        final id? => () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => ReportScreen(id: id)),
        ),
        null => null,
      },
    );
  }
}
