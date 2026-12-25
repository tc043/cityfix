import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../texts/texts.dart';
import 'messages.dart';

/// What every form does: it checks the fields, sends one thing at a time, and shows what is wrong
/// at the field that it is about or, if there is none, as the [problem] of the page.
mixin FormSender<T extends StatefulWidget> on State<T> {
  final form = GlobalKey<FormState>();
  final _refused = <String, String>{};

  /// The fields that the server may name as wrong. Their validators ask [refused].
  Set<String> get fields;

  bool busy = false;
  String? problem;

  /// What the server said about a field, until the user changes it.
  String? refused(String field) => _refused[field];
  void changed(String field) => _refused.remove(field);

  /// The form stays off after [send] is through, since the page closes then.
  Future<void> submit(Future<void> Function() send) async {
    if (busy) return;
    _refused.clear();
    setState(() => problem = null);
    if (!_check()) return;
    setState(() => busy = true);
    try {
      await send();
      return;
    } on ApiException catch (error) {
      if (fields.contains(error.field)) {
        _refused[error.field!] = error.message;
      } else if (!error.isLoggedOut) {
        // Or the login is above this page now, and says it.
        problem = error.message;
      }
    } on Exception catch (error) {
      if (!mounted) return;
      problem = describeError(context.texts, error);
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (_refused.isNotEmpty) _check();
  }

  bool _check() {
    final wrong = form.currentState!.validateGranularly();
    if (wrong.isEmpty) return true;
    // On a small screen, it may be far above the button or, in a dialog, below it.
    scrollTo(() => wrong.first.mounted ? wrong.first.context : null);
    return false;
  }

  void close([Object? result]) {
    if (mounted) closePage(context, result);
  }
}

/// Closes this page and any question above it, but no other page that may be there, such as the
/// login. Does nothing if the user has left the page already.
void closePage(BuildContext context, [Object? result]) {
  final route = ModalRoute.of(context);
  if (route == null || !route.isActive) return;
  final navigator = Navigator.of(context)
    ..popUntil((above) => above == route || above is PageRoute);
  route.isCurrent ? navigator.pop(result) : navigator.removeRoute(route);
}

/// Brings [what] into view if it is not. It may be larger in the next frame, or only be there then.
void scrollTo(BuildContext? Function() what) => WidgetsBinding.instance.addPostFrameCallback((_) {
  final place = what();
  if (place == null) return;
  // Only one of them does something, unless there is no room for all of it.
  for (final policy in const [
    ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    ScrollPositionAlignmentPolicy.keepVisibleAtStart,
  ]) {
    Scrollable.ensureVisible(
      place,
      duration: const Duration(milliseconds: 200),
      alignmentPolicy: policy,
    );
  }
});

/// The fields of a form below each other. They scroll, and are not wider than looks good.
class FormBody extends StatelessWidget {
  const FormBody({
    super.key,
    required this.form,
    this.alignment = Alignment.topCenter,
    this.maxWidth = 400,
    this.busy = false,
    required this.children,
  });

  final GlobalKey<FormState> form;
  final Alignment alignment;
  final double maxWidth;

  /// Whether nothing in it can be changed.
  final bool busy;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: alignment,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Form(
              key: form,
              child: AutofillGroup(
                // Only what the server took is worth keeping: see [keepPassword].
                onDisposeAction: AutofillContextAction.cancel,
                child: IgnorePointer(
                  ignoring: busy,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: children,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Lets the phone offer to keep the password that was typed. Call it when the server took it.
void keepPassword() => TextInput.finishAutofillContext();

/// What is wrong with the whole form.
class FormProblem extends StatelessWidget {
  const FormProblem(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(message, style: TextStyle(color: colors.onErrorContainer)),
        ),
      ),
    );
  }
}

/// The button that sends a form. It is off while that is going on.
class SubmitButton extends StatelessWidget {
  const SubmitButton(this.label, {super.key, required this.busy, required this.onPressed});

  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : onPressed,
    child: busy
        ? SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5, semanticsLabel: label),
          )
        : Text(label),
  );
}

/// Asks before the user leaves a page with something that would be lost.
class UnsavedGuard extends StatelessWidget {
  const UnsavedGuard({
    super.key,
    required this.unsaved,
    this.busy = false,
    this.text,
    required this.child,
  });

  final bool unsaved;

  /// Whether the user has to stay: it may be done already, and nobody would hear if not.
  final bool busy;

  /// In place of [AppTexts.entriesLost].
  final String? text;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !unsaved && !busy,
    onPopInvokedWithResult: (popped, _) async {
      if (popped || busy) return;
      final leave = await confirm(
        context,
        title: context.texts.leaveThisPage,
        text: text ?? context.texts.entriesLost,
        action: context.texts.leave,
      );
      if (leave && context.mounted) Navigator.pop(context);
    },
    child: child,
  );
}

/// The name of the user.
class NameField extends StatelessWidget {
  const NameField({
    super.key,
    required this.controller,
    required this.refused,
    required this.onChanged,
    required this.action,
    this.onSubmitted,
  });

  final TextEditingController controller;

  /// Gives what the server said about the name.
  final String? Function() refused;
  final ValueChanged<String> onChanged;
  final TextInputAction action;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: TextInputType.name,
    textCapitalization: TextCapitalization.words,
    textInputAction: action,
    autofillHints: const [AutofillHints.name],
    autovalidateMode: AutovalidateMode.onUserInteractionIfError,
    validator: (text) => checkName(text!)?.call(context.texts) ?? refused(),
    onChanged: onChanged,
    onFieldSubmitted: (_) => onSubmitted?.call(),
    decoration: InputDecoration(
      labelText: context.texts.name,
      helperText: context.texts.nameHint,
      helperMaxLines: 3,
      errorMaxLines: 6,
    ),
  );
}
