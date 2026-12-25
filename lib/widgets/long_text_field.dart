import 'package:material_ui/material_ui.dart';

import '../texts/texts.dart';

/// Takes a text of more than a line. It counts only when the end is near, and never cuts off what
/// was pasted.
class LongTextField extends StatelessWidget {
  const LongTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.maxLength,
    this.error,
    this.validator,
    this.enabled = true,
    this.minLines = 1,
    this.maxLines = 4,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final int maxLength;
  final String? error;

  /// For a field of a form, in place of [error].
  final FormFieldValidator<String>? validator;
  final bool enabled;
  final int minLines;
  final int maxLines;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final length = controller.text.trim().characters.length;
      return TextFormField(
        controller: controller,
        enabled: enabled,
        minLines: minLines,
        maxLines: maxLines,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        validator: validator,
        onChanged: onChanged,
        decoration: InputDecoration(
          labelText: label,
          alignLabelWithHint: true,
          errorText: error,
          errorMaxLines: 3,
          counterText: length > maxLength * 0.9 ? context.texts.lengthOf(length, maxLength) : null,
          counterStyle: length > maxLength
              ? TextStyle(color: Theme.of(context).colorScheme.error)
              : null,
        ),
      );
    },
  );
}
