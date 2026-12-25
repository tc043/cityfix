import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/session.dart';
import '../texts/texts.dart';
import 'content_width.dart';

ImageProvider _full(BuildContext context, String path) =>
    NetworkImage('${context.read<Session>().client.photoUrl(path)}');

/// About as wide as it is shown in a list: at their full size, a dozen photos fill the memory. It
/// stays the same when the phone is turned, or all of them would have to come again.
ImageProvider _small(BuildContext context, String path) {
  final width = MediaQuery.sizeOf(context).shortestSide < 600 ? 360 : maxContentWidth;
  return ResizeImage(
    _full(context, path),
    // More than two pixels for each make no difference that one sees here.
    width: (width * min(2, MediaQuery.devicePixelRatioOf(context))).round(),
  );
}

/// The photo of a report, as wide as there is room.
class ReportPhoto extends StatefulWidget {
  const ReportPhoto(this.path, {super.key, this.height = 200});

  final String path;
  final double height;

  @override
  State<ReportPhoto> createState() => _ReportPhotoState();
}

class _ReportPhotoState extends State<ReportPhoto> {
  /// An [Image] that has failed never tries again, but one with another key does.
  int _try = 0;
  bool _failed = false;

  /// The list or the page around it has loaded, so the network may be back.
  @override
  void didUpdateWidget(ReportPhoto old) {
    super.didUpdateWidget(old);
    if (_failed) _try++;
    _failed = false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ColoredBox(
        color: colors.surfaceContainerHighest,
        child: Image(
          key: ValueKey(_try),
          image: _small(context, widget.path),
          width: double.infinity,
          height: widget.height,
          fit: BoxFit.cover,
          semanticLabel: context.texts.photoOfProblem,
          errorBuilder: (_, _, _) {
            _failed = true;
            return SizedBox(
              width: double.infinity,
              height: widget.height,
              child: Icon(Icons.broken_image, color: colors.onSurfaceVariant, size: 48),
            );
          },
        ),
      ),
    );
  }
}

/// The whole photo, to look at closely.
class PhotoScreen extends StatelessWidget {
  const PhotoScreen(this.path, {super.key});

  final String path;

  @override
  Widget build(BuildContext context) {
    // The page before has it already, so it is there at once, and also without a network.
    final small = Image(
      image: _small(context, path),
      fit: BoxFit.contain,
      semanticLabel: context.texts.photoOfProblem,
      loadingBuilder: (_, photo, progress) =>
          progress == null ? photo : const Center(child: CircularProgressIndicator()),
      errorBuilder: (_, _, _) => Center(child: Text(context.texts.photoNotLoaded)),
    );
    return Scaffold(
      appBar: AppBar(title: Text(context.texts.photo)),
      body: InteractiveViewer(
        maxScale: 8,
        child: SizedBox.expand(
          child: Image(
            image: _full(context, path),
            fit: BoxFit.contain,
            semanticLabel: context.texts.photoOfProblem,
            frameBuilder: (_, photo, frame, _) => frame == null ? small : photo,
            errorBuilder: (_, _, _) => small,
          ),
        ),
      ),
    );
  }
}
