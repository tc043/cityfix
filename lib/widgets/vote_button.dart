import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/report_events.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import 'messages.dart';

/// Votes for a report, or takes the vote back. It changes at once, and goes back if the server says
/// no. For the user's own report, it only shows the number.
class VoteButton extends StatefulWidget {
  const VoteButton(this.report, {super.key, this.long = false});

  final Report report;

  /// Whether there is room to say what the number is.
  final bool long;

  @override
  State<VoteButton> createState() => _VoteButtonState();
}

class _VoteButtonState extends State<VoteButton> {
  /// What the button shows from the tap until the list or page has loaded the report again.
  ({bool voted, int votes})? _shown;
  bool _busy = false;

  @override
  void didUpdateWidget(VoteButton old) {
    super.didUpdateWidget(old);
    if (!_busy && !identical(widget.report, old.report)) _shown = null;
  }

  ({bool voted, int votes}) get _now =>
      _shown ?? (voted: widget.report.voted, votes: widget.report.votes);

  Future<void> _vote() async {
    final events = context.read<ReportEvents>();
    final before = widget.report;
    final (:voted, :votes) = _now;
    setState(() {
      _busy = true;
      _shown = (voted: !voted, votes: voted ? votes - 1 : votes + 1);
    });
    Report? report;
    var isRefused = false;
    try {
      final client = context.read<Session>().client;
      report = await client.vote(widget.report.id, on: !voted);
      _shown = (voted: report.voted, votes: report.votes);
    } on Exception catch (error) {
      _shown = null;
      isRefused = error is ApiException;
      if (mounted) showMessage(context, describeError(context.texts, error), isError: true);
    }
    _busy = false;
    if (mounted) setState(() {});
    // After a no, everything loads again: the report may be gone. Also if it may have changed
    // meanwhile: the answer can be older than that.
    if (report != null || isRefused) {
      events.changed(mounted && identical(widget.report, before) ? report : null, before);
    }
  }

  void _sayWhyNot() => showMessage(context, context.texts.ownVote);

  @override
  Widget build(BuildContext context) {
    final (:voted, :votes) = _now;
    final mine = widget.report.mine;
    final colors = Theme.of(context).colorScheme;
    final color = voted ? colors.primary : colors.onSurfaceVariant;
    final words = widget.long ? context.texts.votes(votes) : '$votes';
    // Or a screen reader takes what is said here for a part of the card around it.
    return MergeSemantics(
      child: Semantics(
        toggled: mine ? null : voted,
        child: Tooltip(
          message: mine
              ? context.texts.ownVote
              : voted
              ? context.texts.takeBackVote
              : context.texts.voteForThis,
          // While the button is off, a second tap would go through it and open the card.
          child: GestureDetector(
            onTap: () {},
            excludeFromSemantics: true,
            child: TextButton.icon(
              // It is off for a moment only, which should not flicker.
              style: TextButton.styleFrom(foregroundColor: color, disabledForegroundColor: color),
              onPressed: mine
                  ? _sayWhyNot
                  : _busy
                  ? null
                  : _vote,
              icon: Icon(voted ? Icons.thumb_up : Icons.thumb_up_outlined),
              label: Text(words),
            ),
          ),
        ),
      ),
    );
  }
}
