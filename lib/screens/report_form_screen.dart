import 'dart:typed_data';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/outbox.dart';
import '../texts/texts.dart';
import '../widgets/content_width.dart';
import '../widgets/forms.dart';
import '../widgets/long_text_field.dart';
import '../widgets/messages.dart';
import '../widgets/photo_field.dart';
import '../widgets/place_picker.dart';

/// Reports a problem.
class ReportFormScreen extends StatefulWidget {
  const ReportFormScreen({super.key});

  @override
  State<ReportFormScreen> createState() => _ReportFormScreenState();
}

class _ReportFormScreenState extends State<ReportFormScreen> with FormSender {
  /// One for the whole form: sending again after an answer got lost does not report it twice.
  final _id = Outbox.newId();
  final _description = TextEditingController();
  Uint8List? _photo;
  Place? _place;

  /// Whether the phone has the report while it is being sent. If not, it is only here.
  bool _kept = false;

  @override
  Set<String> get fields => const {'description', 'photo', 'place'};

  /// Whether something would be lost. Where the phone was found is no work of the user.
  bool get _unsaved =>
      !(busy && _kept) &&
      (_description.text.trim().isNotEmpty || _photo != null || (_place?.isTapped ?? false));

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _send() => submit(() async {
    final place = _place!;
    // The user may leave while a photo is on its way. Then the page below tells how it went.
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context)!;
    _kept = false;
    final bool sent;
    try {
      sent = await context.read<Outbox>().send(
        NewReport(
          id: _id,
          description: _description.text.trim(),
          latitude: place.point.latitude,
          longitude: place.point.longitude,
          address: place.address,
          createdAt: DateTime.now(),
          photo: _photo,
        ),
        onKept: () => setState(() => _kept = true),
      );
    } on Exception catch (error) {
      if (route.isActive) rethrow;
      if (navigator.mounted) {
        showMessage(
          navigator.context,
          describeError(navigator.context.texts, error),
          isError: true,
        );
      }
      return;
    }
    if (navigator.mounted) {
      showMessage(
        navigator.context,
        sent
            ? 'Reported. Thank you!'
            : "Your report can't be sent right now. CityFix keeps it and sends it later.",
      );
    }
    close();
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _description,
    builder: (_, page) => UnsavedGuard(
      unsaved: _unsaved,
      text: busy
          ? 'Your report is still being sent. If that fails, it will be lost.'
          : 'What you entered here will be lost.',
      child: page!,
    ),
    child: Scaffold(
      appBar: AppBar(title: const Text('Report a problem')),
      body: FormBody(
        form: form,
        maxWidth: maxContentWidth,
        busy: busy,
        children: [
          LongTextField(
            controller: _description,
            label: 'What is the problem?',
            maxLength: maxDescriptionLength,
            enabled: !busy,
            minLines: 3,
            maxLines: 8,
            validator: (text) =>
                checkDescription(text!)?.call(context.texts) ?? refused('description'),
            onChanged: (_) => changed('description'),
          ),
          PhotoField(
            photo: _photo,
            refused: () => refused('photo'),
            onChanged: (photo) => setState(() {
              _photo = photo;
              changed('photo');
            }),
          ),
          FormField<void>(
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            validator: (_) => switch (_place?.point) {
              null => 'Please tap the map where the problem is.',
              final point =>
                checkPlace(point.latitude, point.longitude)?.call(context.texts) ??
                    refused('place'),
            },
            builder: (field) => PlacePicker(
              error: field.errorText,
              onChanged: (place) {
                setState(() => _place = place);
                changed('place');
                field.didChange(null);
              },
            ),
          ),
          if (problem case final problem?) FormProblem(problem),
          SubmitButton('Send report', busy: busy, onPressed: _send),
        ],
      ),
    ),
  );
}
