import 'dart:async';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/pager.dart';
import '../data/report_events.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import 'ask_why.dart';
import 'avatar.dart';
import 'content_width.dart';
import 'forms.dart';
import 'long_text_field.dart';
import 'messages.dart';
import 'more_menu.dart';
import 'pager_end.dart';
import 'person_link.dart';
import 'problem.dart';

/// The comments on a report, newest first, below its [header]. The field for a new one stays at the
/// bottom while the rest scrolls.
class Comments extends StatefulWidget {
  const Comments(
    this.pager, {
    super.key,
    required this.report,
    required this.header,
    required this.onRefresh,
    required this.onBlock,
    this.startHere = false,
  });

  final Pager<Comment> pager;
  final Report report;
  final Widget header;

  /// Loads the report and the comments again, when the user pulls.
  final Future<void> Function() onRefresh;

  /// Called with the author of a comment. Null while something else is being done.
  final ValueChanged<Person>? onBlock;

  /// Whether to scroll past the [header] at first.
  final bool startHere;

  @override
  State<Comments> createState() => _CommentsState();
}

class _CommentsState extends State<Comments> {
  Pager<Comment> get _pager => widget.pager;

  /// How many comments the report has as far as this list knows.
  late int _count;
  late bool _goToTitle = widget.startHere;
  final _title = GlobalKey();
  final _text = TextEditingController();
  String? _error;
  bool _sending = false;

  /// The comments that are being removed.
  final _leaving = <int>{};

  @override
  void initState() {
    super.initState();
    _count = widget.report.comments;
    _pager.addListener(_changed);
  }

  @override
  void didUpdateWidget(Comments old) {
    super.didUpdateWidget(old);
    if (widget.report.comments == _count) return;
    _count = widget.report.comments;
    // Others have written or removed some. If the list is loading, it gets them already.
    if (!_pager.loading) unawaited(_pager.load());
  }

  @override
  void dispose() {
    _pager.removeListener(_changed);
    _text.dispose();
    super.dispose();
  }

  void _changed() {
    setState(() {});
    if (!_goToTitle || _pager.loading) return;
    _goToTitle = false;
    _showTitle();
  }

  /// One more or less by the user. The page and the lists need not ask the server for that, unless
  /// they are just doing so, or the page is closed: then the number may be another one by now.
  void _changeCount(ReportEvents events, int by) {
    if (!mounted || _pager.loading) return events.changed();
    final report = widget.report;
    _count = report.comments + by;
    events.changed(Report.fromJson({...report.toJson(), 'comments': _count}), report);
  }

  void _showTitle() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final title = _title.currentContext;
    if (title == null || !title.mounted) return;
    unawaited(Scrollable.ensureVisible(title, duration: const Duration(milliseconds: 300)));
  });

  Future<void> _send() async {
    final text = _text.text;
    if (checkComment(text) case final error?) {
      return setState(() => _error = error(context.texts));
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final events = context.read<ReportEvents>();
    try {
      final comment = await context.read<Session>().client.addComment(widget.report.id, text);
      // If only the answer got lost the last time, it may be here already.
      if (!_pager.has(comment)) _changeCount(events, 1);
      if (!mounted) return;
      _text.clear();
      _pager.addFirst(comment);
      _showTitle();
    } on Exception catch (error) {
      // Below the text, which is still there to be sent again.
      final isLoggedOut = error is ApiException && error.isLoggedOut;
      // Or the login is above this page now, and says it.
      if (mounted && !isLoggedOut) setState(() => _error = describeError(context.texts, error));
      if (error is ApiException) events.changed();
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _remove(Comment comment) async {
    final events = context.read<ReportEvents>();
    final session = context.read<Session>();
    setState(() => _leaving.add(comment.id));
    var done = false;
    Object? failure;
    try {
      done = await askToDelete(
        context,
        title: context.texts.deleteCommentQuestion,
        text: context.texts.cantBeUndone,
        mine: comment.mine,
        delete: (reason) => session.client.removeComment(comment.id, reason: reason),
      );
    } on ApiException catch (error) {
      // Somebody else was faster.
      done = error.statusCode == 404;
      if (!done) failure = error;
      // The user is no longer one of the staff, and has to see that.
      if (error.statusCode == 403) unawaited(session.refresh());
    } on Exception catch (error) {
      failure = error;
    }
    _leaving.remove(comment.id);
    // The page may have loaded again meanwhile, without it.
    if (done && _pager.has(comment)) _changeCount(events, -1);
    if (!mounted) return;
    done ? _pager.remove(comment) : setState(() {});
    if (failure != null) {
      showMessage(context, describeError(context.texts, failure), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isStaff = context.select((Session session) => session.account?.role.isStaff ?? false);
    final comments = _pager.items ?? const [];
    final page = SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final sides = EdgeInsets.symmetric(horizontal: sideSpace(constraints.maxWidth));
          return Column(
            children: [
              Expanded(
                // The keyboard goes through all of it, also what is out of view, before the field.
                child: FocusTraversalGroup(
                  child: RefreshIndicator(
                    onRefresh: widget.onRefresh,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: sides,
                          sliver: SliverToBoxAdapter(child: widget.header),
                        ),
                        SliverPadding(
                          padding: sides,
                          sliver: SliverToBoxAdapter(
                            child: Padding(
                              key: _title,
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                              child: Text(
                                context.texts.commentsTitle(widget.report.comments),
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                          ),
                        ),
                        if (_pager.items != null && _pager.error != null)
                          SliverPadding(
                            padding:
                                sides + const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            sliver: SliverToBoxAdapter(
                              child: ProblemLine(
                                _pager.error!,
                                onRetry: _pager.loading ? null : _pager.load,
                              ),
                            ),
                          ),
                        SliverPadding(
                          padding: sides,
                          sliver: SliverList.builder(
                            itemCount: comments.length + 1,
                            itemBuilder: (context, index) {
                              if (index == comments.length) {
                                return PagerEnd(_pager, empty: context.texts.noComments);
                              }
                              final comment = comments[index];
                              return _CommentLine(
                                comment,
                                key: ValueKey(comment.id),
                                menu: comment.mine
                                    ? null
                                    : MoreMenu(
                                        widget.report,
                                        comment: comment,
                                        onBlock: widget.onBlock,
                                      ),
                                mayRemove: comment.mine || isStaff,
                                onRemove: _leaving.contains(comment.id)
                                    ? null
                                    : () => _remove(comment),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // With a keyboard on a phone on its side, there is hardly any room left.
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: constraints.maxHeight),
                child: Padding(padding: sides, child: _buildField(constraints.maxHeight)),
              ),
            ],
          );
        },
      ),
    );
    return ListenableBuilder(
      listenable: _text,
      builder: (_, page) => UnsavedGuard(
        unsaved: _text.text.trim().isNotEmpty,
        text: _sending ? context.texts.commentBeingSent : null,
        child: page!,
      ),
      child: page,
    );
  }

  Widget _buildField(double room) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: LongTextField(
            controller: _text,
            label: context.texts.writeComment,
            maxLength: maxCommentLength,
            error: _error,
            enabled: !_sending,
            // Most of the room is for what the others wrote.
            maxLines: (room * 0.4 / MediaQuery.textScalerOf(context).scale(24)).floor().clamp(1, 4),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
        ),
        ListenableBuilder(
          listenable: _text,
          builder: (context, _) => IconButton(
            tooltip: context.texts.send,
            onPressed: _sending || _text.text.trim().isEmpty ? null : _send,
            icon: _sending
                ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator())
                : const Icon(Icons.send),
          ),
        ),
      ],
    ),
  );
}

class _CommentLine extends StatelessWidget {
  const _CommentLine(
    this.comment, {
    super.key,
    required this.menu,
    required this.mayRemove,
    required this.onRemove,
  });

  final Comment comment;

  /// Only at a comment of somebody else.
  final Widget? menu;
  final bool mayRemove;

  /// Null while it is being removed.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          PersonLink(comment.author, isPicture: true, child: Avatar(comment.author)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PersonLink(
                      comment.author,
                      child: Text(
                        comment.author.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    if (comment.author.isStaff) const _StaffMark(),
                  ],
                ),
                Text(
                  describeTime(context.texts, comment.createdAt),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(comment.text),
              ],
            ),
          ),
          if (mayRemove)
            IconButton(
              tooltip: context.texts.deleteComment(comment.author.name),
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline),
            ),
          ?menu,
        ],
      ),
    );
  }
}

/// Says that somebody speaks for the city, whatever name anybody else gives themselves.
class _StaffMark extends StatelessWidget {
  const _StaffMark();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        Icon(Icons.verified_user, size: 14, color: color),
        Flexible(
          child: Text(
            context.texts.staff,
            style: theme.textTheme.labelMedium?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
