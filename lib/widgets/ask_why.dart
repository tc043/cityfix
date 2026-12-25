import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';

import '../texts/texts.dart';
import 'forms.dart';
import 'long_text_field.dart';
import 'messages.dart';

/// Asks staff why they do something, and does it with [send]. The question stays open until that is
/// through, so what they typed is still there after a failure. Gives whether it is done, and throws
/// what no other try can change: what this is about is gone, or the user is none of the staff any
/// more.
Future<bool> askWhy(
  BuildContext context, {
  required String title,
  required List<Widget> about,
  required String action,
  bool needed = true,
  String? option,
  required Future<void> Function(String? reason, {required bool option}) send,
}) async {
  final result = await showDialog<Object>(
    context: context,
    // A tap next to it would throw away what they typed.
    barrierDismissible: false,
    builder: (_) => _WhyDialog(
      title: title,
      about: about,
      action: action,
      needed: needed,
      option: option,
      send: send,
    ),
  );
  if (result case final ApiException error) throw error;
  return result == true;
}

/// Asks before a report or a comment is deleted, and does it with [delete]. Staff have to say why if
/// it is not [mine]. Gives whether it is done, or throws why it can't be.
Future<bool> askToDelete(
  BuildContext context, {
  required String title,
  required String text,
  required bool mine,
  required Future<void> Function(String? reason) delete,
}) async {
  final texts = context.texts;
  if (!mine) {
    return askWhy(
      context,
      title: title,
      about: [Text(text), Text(texts.authorReadsReason)],
      action: texts.delete,
      send: (reason, {required option}) => delete(reason),
    );
  }
  final sure = await confirm(context, title: title, text: text, action: texts.delete);
  if (sure) await delete(null);
  return sure;
}

class _WhyDialog extends StatefulWidget {
  const _WhyDialog({
    required this.title,
    required this.about,
    required this.action,
    required this.needed,
    required this.option,
    required this.send,
  });

  final String title;

  /// What there is to know before one answers.
  final List<Widget> about;
  final String action;

  /// Whether nothing happens without a reason.
  final bool needed;

  /// Something more that can be switched on, if there is anything.
  final String? option;
  final Future<void> Function(String? reason, {required bool option}) send;

  @override
  State<_WhyDialog> createState() => _WhyDialogState();
}

class _WhyDialogState extends State<_WhyDialog> with FormSender {
  final _reason = TextEditingController();
  final _problem = GlobalKey();
  bool _option = false;

  /// The server calls it by both names.
  @override
  Set<String> get fields => const {'reason', 'note'};

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String? get _typed {
    final text = _reason.text.trim();
    return text.isEmpty ? null : text;
  }

  Future<void> _send() async {
    await submit(() async {
      try {
        await widget.send(_typed, option: _option);
      } on ApiException catch (error) {
        if (error.statusCode case 403 || 404) return close(error);
        rethrow;
      }
      close(true);
    });
    if (problem != null) scrollTo(() => _problem.currentContext);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _reason,
    builder: (_, dialog) => UnsavedGuard(unsaved: _typed != null, busy: busy, child: dialog!),
    child: AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        child: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              ...widget.about,
              LongTextField(
                controller: _reason,
                label: widget.needed ? context.texts.reason : context.texts.note,
                maxLength: maxReasonLength,
                enabled: !busy,
                validator: (_) => _typed == null && !widget.needed
                    ? null
                    : checkReason(_reason.text)?.call(context.texts) ??
                          refused('reason') ??
                          refused('note'),
                onChanged: (_) => fields.forEach(changed),
              ),
              if (widget.option case final option?)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(option),
                  subtitle: Text(context.texts.cantBeUndone),
                  value: _option,
                  onChanged: busy ? null : (on) => setState(() => _option = on),
                ),
              if (problem case final problem?) FormProblem(problem, key: _problem),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.maybePop(context),
          child: Text(context.texts.cancel),
        ),
        SubmitButton(widget.action, busy: busy, onPressed: _send),
      ],
    ),
  );
}
