import 'dart:async';
import 'dart:typed_data';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/device.dart';
import '../data/outbox.dart';
import '../data/photo.dart';
import '../widgets/content_width.dart';
import '../widgets/long_text_field.dart';
import '../widgets/messages.dart';
import '../widgets/place_picker.dart';

/// Reports a problem.
class ReportFormScreen extends StatefulWidget {
  const ReportFormScreen({super.key});

  @override
  State<ReportFormScreen> createState() => _ReportFormScreenState();
}

/// The parts of the form, as the server calls them when one is wrong.
enum _Field { description, photo, place }

class _ReportFormScreenState extends State<ReportFormScreen> {
  /// One for the whole form: sending again after an answer got lost does not report it twice.
  final _id = Outbox.newId();
  final _description = TextEditingController();
  final _keys = {for (final field in _Field.values) field: GlobalKey()};
  final _errors = <_Field, String>{};
  Uint8List? _photo;
  Place? _place;
  bool _picking = false;
  bool _sending = false;

  /// Whether something would be lost. Where the phone was found is no work of the user.
  bool get _hasInput =>
      _description.text.trim().isNotEmpty || _photo != null || (_place?.isTapped ?? false);

  @override
  void initState() {
    super.initState();
    unawaited(_findLostPhoto());
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  /// Android may have closed the app while the user took a photo.
  Future<void> _findLostPhoto() async {
    final photo = await context.read<Device>().lostPhoto();
    if (mounted && photo != null) setState(() => _photo ??= photo);
  }

  Future<void> _pickPhoto({required bool camera}) async {
    setState(() {
      _picking = true;
      _errors.remove(_Field.photo);
    });
    try {
      final photo = await context.read<Device>().pickPhoto(camera: camera);
      if (photo != null) _photo = photo;
    } on PhotoException catch (error) {
      _errors[_Field.photo] = error.message;
    }
    if (mounted) setState(() => _picking = false);
  }

  Future<void> _send() async {
    final place = _place;
    final problems = {
      _Field.description: ?checkDescription(_description.text),
      if (place == null)
        _Field.place: 'Please tap the map where the problem is.'
      else
        _Field.place: ?checkPlace(place.point.latitude, place.point.longitude),
    };
    if (place == null || problems.isNotEmpty) return _show(problems);
    setState(() {
      _sending = true;
      _errors.clear();
    });
    // The user may leave while a photo is on its way. Then the page below tells how it went.
    final navigator = Navigator.of(context);
    String message;
    var done = true;
    try {
      final sent = await context.read<Outbox>().send(
        NewReport(
          id: _id,
          description: _description.text.trim(),
          latitude: place.point.latitude,
          longitude: place.point.longitude,
          address: place.address,
          createdAt: DateTime.now(),
          photo: _photo,
        ),
      );
      message = sent
          ? 'Reported. Thank you!'
          : "Your report can't be sent right now. CityFix keeps it and sends it later.";
    } on Exception catch (error) {
      message = describeError(error);
      done = false;
      final name = error is ApiException ? error.field : null;
      if (_Field.values.asNameMap()[name] case final field? when mounted) {
        setState(() => _sending = false);
        return _show({field: message});
      }
    }
    if (navigator.mounted) showMessage(navigator.context, message, isError: !done);
    if (!mounted) return;
    setState(() => _sending = false);
    if (done && ModalRoute.of(context)!.isCurrent) navigator.pop();
  }

  /// Shows what is wrong, and goes to the first of it.
  void _show(Map<_Field, String> problems) {
    setState(() {
      _errors
        ..clear()
        ..addAll(problems);
    });
    final first = _Field.values.firstWhere(problems.containsKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final part = _keys[first]!.currentContext;
      if (part == null || !part.mounted) return;
      unawaited(Scrollable.ensureVisible(part, duration: const Duration(milliseconds: 300)));
    });
  }

  Future<void> _askToLeave() async {
    final sure = await confirm(
      context,
      title: 'Discard this report?',
      text: 'What you entered here will be lost.',
      action: 'Discard',
    );
    if (sure && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _sending || !_hasInput,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) unawaited(_askToLeave());
    },
    child: Scaffold(
      appBar: AppBar(title: const Text('Report a problem')),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: 16 + sideSpace(constraints.maxWidth),
              vertical: 16,
            ),
            child: IgnorePointer(
              ignoring: _sending,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  LongTextField(
                    key: _keys[_Field.description],
                    controller: _description,
                    label: 'What is the problem?',
                    maxLength: maxDescriptionLength,
                    error: _errors[_Field.description],
                    enabled: !_sending,
                    minLines: 3,
                    maxLines: 8,
                    // Also for the question before leaving.
                    onChanged: (_) => setState(() => _errors.remove(_Field.description)),
                  ),
                  KeyedSubtree(key: _keys[_Field.photo], child: _buildPhoto()),
                  PlacePicker(
                    key: _keys[_Field.place],
                    error: _errors[_Field.place],
                    onChanged: (place) => setState(() {
                      _place = place;
                      _errors.remove(_Field.place);
                    }),
                  ),
                  FilledButton.icon(
                    onPressed: _sending || _picking ? null : _send,
                    icon: _sending
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator())
                        : const Icon(Icons.send),
                    label: Text(_sending ? 'Sending…' : 'Send report'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildPhoto() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      if (_photo case final photo?) ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.memory(
            photo,
            height: 200,
            width: double.infinity,
            fit: BoxFit.cover,
            semanticLabel: 'Your photo',
          ),
        ),
        TextButton.icon(
          onPressed: () => setState(() {
            _photo = null;
            _errors.remove(_Field.photo);
          }),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Remove photo'),
        ),
      ] else
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (context.read<Device>().hasCamera)
              OutlinedButton.icon(
                onPressed: _picking ? null : () => _pickPhoto(camera: true),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Take a photo'),
              ),
            OutlinedButton.icon(
              onPressed: _picking ? null : () => _pickPhoto(camera: false),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Choose a photo'),
            ),
          ],
        ),
      if (_picking) const LinearProgressIndicator(),
      if (_errors[_Field.photo] case final error?)
        Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ],
  );
}
