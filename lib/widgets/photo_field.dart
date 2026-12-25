import 'dart:async';
import 'dart:typed_data';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/device.dart';
import '../data/session.dart';
import '../data/settings.dart';
import '../texts/texts.dart';
import 'avatar.dart';
import 'messages.dart';

/// A photo in a form, to choose, take or remove: of a problem or, with a [person], of them.
class PhotoField extends StatefulWidget {
  const PhotoField({
    super.key,
    this.person,
    required this.photo,
    this.refused,
    required this.onChanged,
  });

  /// Who is shown as long as there is no new [photo].
  final Person? person;
  final Uint8List? photo;

  /// Gives what the server said about the photo.
  final String? Function()? refused;

  /// Gets the new photo, or null to have none.
  final ValueChanged<Uint8List?> onChanged;

  @override
  State<PhotoField> createState() => _PhotoFieldState();
}

class _PhotoFieldState extends State<PhotoField> {
  static const _radius = 48.0;

  final _field = GlobalKey<FormFieldState<void>>();
  bool _picking = false;
  Object? _problem;

  // Nobody sees a person larger than the circle below.
  late final _longestSide = widget.person == null ? 1600 : 512;

  /// So that a lost photo does not turn up somewhere else, or with somebody else.
  late final _purpose =
      '${widget.person == null ? 'report' : 'person'} ${context.read<Session>().owner}';

  @override
  void initState() {
    super.initState();
    unawaited(_findLost());
  }

  /// Android may have closed the app while the user took a photo.
  Future<void> _findLost() async {
    final settings = context.read<Settings>();
    if (settings.photoFor != _purpose) return;
    final photo = await context.read<Device>().lostPhoto(longestSide: _longestSide);
    settings.photoFor = null;
    if (mounted && photo != null && widget.photo == null) _change(photo);
  }

  void _change(Uint8List? photo) {
    widget.onChanged(photo);
    _problem = null;
    _field.currentState!.didChange(null);
  }

  Future<void> _pick({required bool camera}) async {
    setState(() {
      _picking = true;
      _problem = null;
    });
    final settings = context.read<Settings>()..photoFor = _purpose;
    Uint8List? photo;
    try {
      photo = await context.read<Device>().pickPhoto(camera: camera, longestSide: _longestSide);
    } on Exception catch (error) {
      _problem = error;
    }
    // It has the email of the user in it.
    settings.photoFor = null;
    if (!mounted) return;
    setState(() => _picking = false);
    if (photo != null) _change(photo);
  }

  Widget? get _picture => switch ((widget.photo, widget.person)) {
    (null, null) => null,
    (null, final person?) => Avatar(person, radius: _radius),
    (final photo?, null) => ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.memory(
        photo,
        height: 200,
        width: double.infinity,
        fit: BoxFit.cover,
        semanticLabel: context.texts.yourPhoto,
      ),
    ),
    (final photo?, _) => Semantics(
      image: true,
      label: context.texts.yourPhoto,
      child: CircleAvatar(radius: _radius, foregroundImage: MemoryImage(photo)),
    ),
  };

  @override
  Widget build(BuildContext context) => FormField<void>(
    key: _field,
    autovalidateMode: AutovalidateMode.onUserInteractionIfError,
    validator: (_) => _picking ? context.texts.photoNotReady : widget.refused?.call(),
    builder: (field) => Column(
      spacing: 8,
      children: [
        ?_picture,
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton.icon(
              onPressed: _picking ? null : () => _pick(camera: false),
              icon: const Icon(Icons.photo_library),
              label: Text(context.texts.choosePhoto),
            ),
            if (context.read<Device>().hasCamera)
              TextButton.icon(
                onPressed: _picking ? null : () => _pick(camera: true),
                icon: const Icon(Icons.photo_camera),
                label: Text(context.texts.takePhoto),
              ),
            if (widget.photo != null || widget.person?.avatar != null)
              TextButton.icon(
                onPressed: _picking ? null : () => _change(null),
                icon: const Icon(Icons.delete),
                label: Text(context.texts.removePhoto),
              ),
          ],
        ),
        if (_picking) const LinearProgressIndicator(),
        if (_problem == null ? field.errorText : describeError(context.texts, _problem!)
            case final problem?)
          Text(problem, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ],
    ),
  );
}
