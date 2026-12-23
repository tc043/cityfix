import 'dart:typed_data';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/device.dart';
import 'avatar.dart';
import 'messages.dart';

/// The picture of the user, with a way to choose, take or remove it.
class PhotoField extends StatefulWidget {
  const PhotoField({super.key, required this.person, required this.photo, required this.onChanged});

  /// Who is shown as long as there is no new [photo].
  final Person person;
  final Uint8List? photo;

  /// Gets the new photo, or null to have none.
  final ValueChanged<Uint8List?> onChanged;

  @override
  State<PhotoField> createState() => _PhotoFieldState();
}

class _PhotoFieldState extends State<PhotoField> {
  static const _radius = 48.0;

  bool _picking = false;

  Future<void> _pick({required bool camera}) async {
    setState(() => _picking = true);
    Uint8List? photo;
    try {
      photo = await context.read<Device>().pickPhoto(camera: camera);
    } on Object {
      // Not only exceptions: on a computer, asking for the camera is an error.
      if (!mounted) return;
      showMessage(
        context,
        camera
            ? "The camera can't be used. Please check that CityFix may use it."
            : "This photo can't be used. Please try another one.",
        isError: true,
      );
    }
    if (!mounted) return;
    setState(() => _picking = false);
    if (photo != null) widget.onChanged(photo);
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    return Column(
      spacing: 8,
      children: [
        if (photo == null)
          Avatar(widget.person, radius: _radius)
        else
          Semantics(
            image: true,
            label: 'Your new photo',
            child: CircleAvatar(radius: _radius, foregroundImage: MemoryImage(photo)),
          ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton.icon(
              onPressed: _picking ? null : () => _pick(camera: false),
              icon: const Icon(Icons.photo_library),
              label: const Text('Choose a photo'),
            ),
            TextButton.icon(
              onPressed: _picking ? null : () => _pick(camera: true),
              icon: const Icon(Icons.photo_camera),
              label: const Text('Take a photo'),
            ),
            if (photo != null || widget.person.avatar != null)
              TextButton.icon(
                onPressed: _picking ? null : () => widget.onChanged(null),
                icon: const Icon(Icons.delete),
                label: const Text('Remove the photo'),
              ),
          ],
        ),
      ],
    );
  }
}
