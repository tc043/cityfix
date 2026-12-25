import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/report_events.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import 'forms.dart';
import 'long_text_field.dart';
import 'messages.dart';

/// Asks what is wrong with a report, or with a [comment] on it, and tells the staff.
Future<void> showFlagDialog(BuildContext context, Report report, {Comment? comment}) =>
    showDialog(context: context, builder: (_) => _FlagDialog(report, comment));

class _FlagDialog extends StatefulWidget {
  const _FlagDialog(this.report, this.comment);

  final Report report;
  final Comment? comment;

  @override
  State<_FlagDialog> createState() => _FlagDialogState();
}

class _FlagDialogState extends State<_FlagDialog> with FormSender {
  final _note = TextEditingController();
  FlagReason? _reason;

  @override
  Set<String> get fields => const {'note'};

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() => submit(() async {
    final events = context.read<ReportEvents>();
    final note = _note.text.trim();
    try {
      await context.read<Session>().client.flag(
        widget.report.id,
        comment: widget.comment?.id,
        reason: _reason!,
        note: note.isEmpty ? null : note,
      );
    } on ApiException catch (error) {
      // Somebody has removed it already. The page behind has to know.
      if (error.statusCode == 404) events.changed();
      rethrow;
    }
    if (!mounted) return;
    showMessage(context, context.texts.thanksForFlag);
    close();
  });

  /// The other reasons say enough.
  String? _checkNote(String? text) {
    final isNeeded = _reason == FlagReason.other || text!.trim().isNotEmpty;
    return (isNeeded ? checkReason(text!)?.call(context.texts) : null) ?? refused('note');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _note,
    builder: (_, dialog) =>
        UnsavedGuard(unsaved: _note.text.trim().isNotEmpty, busy: busy, child: dialog!),
    child: AlertDialog(
      scrollable: true,
      title: Text(context.texts.reportToStaff),
      content: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Text(context.texts.whatIsWrong),
            RadioGroup<FlagReason>(
              groupValue: _reason,
              onChanged: (reason) => setState(() => _reason = reason),
              child: Column(
                children: [
                  for (final reason in FlagReason.values)
                    RadioListTile(
                      value: reason,
                      enabled: !busy,
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.texts.flagReason(reason)),
                    ),
                ],
              ),
            ),
            LongTextField(
              controller: _note,
              label: context.texts.yourNote,
              maxLength: maxReasonLength,
              enabled: !busy,
              validator: _checkNote,
              onChanged: (_) => changed('note'),
            ),
            if (problem case final problem?) FormProblem(problem),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.maybePop(context),
          child: Text(context.texts.cancel),
        ),
        SubmitButton(context.texts.send, busy: busy, onPressed: _reason == null ? null : _send),
      ],
    ),
  );
}
