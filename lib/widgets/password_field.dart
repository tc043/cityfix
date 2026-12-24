import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';

import '../texts/texts.dart';

/// A password that can be shown.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    this.label,
    this.isNew = false,
    required this.validator,
    this.onChanged,
    this.focusNode,
    this.next,
    this.onSubmitted,
  });

  final TextEditingController controller;

  /// In place of [AppTexts.password].
  final String? label;

  /// Whether the user makes it up now. The phone can then propose one.
  final bool isNew;
  final FormFieldValidator<String> validator;
  final ValueChanged<String>? onChanged;
  final FocusNode? focusNode;

  /// The field after this one. Without it, the button that shows the password would be next.
  final FocusNode? next;

  /// For the last field: what Enter does.
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    focusNode: widget.focusNode,
    obscureText: _hidden,
    autocorrect: false,
    enableSuggestions: false,
    keyboardType: TextInputType.visiblePassword,
    textInputAction: widget.next == null ? TextInputAction.done : TextInputAction.next,
    autofillHints: [widget.isNew ? AutofillHints.newPassword : AutofillHints.password],
    autovalidateMode: AutovalidateMode.onUserInteractionIfError,
    validator: widget.validator,
    onChanged: widget.onChanged,
    onFieldSubmitted: (_) {
      widget.next?.requestFocus();
      widget.onSubmitted?.call();
    },
    decoration: InputDecoration(
      labelText: widget.label ?? context.texts.password,
      errorMaxLines: 6,
      suffixIcon: IconButton(
        tooltip: _hidden ? context.texts.showPassword : context.texts.hidePassword,
        icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
        onPressed: () => setState(() => _hidden = !_hidden),
      ),
    ),
  );
}

/// A new password, twice.
class NewPasswordFields extends StatefulWidget {
  const NewPasswordFields({
    super.key,
    required this.controller,
    this.label,
    this.focusNode,
    required this.refused,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;

  /// In place of [AppTexts.password].
  final String? label;
  final FocusNode? focusNode;

  /// Gives what the server said about the password.
  final String? Function() refused;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  @override
  State<NewPasswordFields> createState() => _NewPasswordFieldsState();
}

class _NewPasswordFieldsState extends State<NewPasswordFields> {
  final _again = TextEditingController();
  final _againNode = FocusNode();

  @override
  void dispose() {
    _again.dispose();
    _againNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    spacing: 16,
    children: [
      PasswordField(
        controller: widget.controller,
        label: widget.label,
        isNew: true,
        validator: (text) => checkPassword(text!)?.call(context.texts) ?? widget.refused(),
        onChanged: widget.onChanged,
        focusNode: widget.focusNode,
        next: _againNode,
      ),
      PasswordField(
        controller: _again,
        label: context.texts.repeatPassword,
        isNew: true,
        validator: (text) => text == widget.controller.text ? null : context.texts.passwordsDiffer,
        focusNode: _againNode,
        onSubmitted: widget.onSubmitted,
      ),
    ],
  );
}
