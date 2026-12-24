import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/session.dart';

/// The picture of a person, or the first letter of the name. The name has to be next to it.
class Avatar extends StatelessWidget {
  const Avatar(this.person, {super.key, this.radius = 18});

  final Person person;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final path = person.avatar;
    final name = person.name.trim();
    // A picture may be 1600 pixels wide. In a long list, that many of them would fill the memory.
    // Twice the width of the circle is enough, also for a picture that is wider than high.
    final width = (radius * 4 * MediaQuery.devicePixelRatioOf(context)).round();
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        foregroundImage: path == null
            ? null
            : ResizeImage(
                NetworkImage('${context.read<Session>().client.photoUrl(path)}'),
                width: width,
                policy: ResizeImagePolicy.fit,
              ),
        onForegroundImageError: path == null ? null : (_, _) {},
        child: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: TextStyle(fontSize: radius * 0.9),
          textScaler: TextScaler.noScaling,
        ),
      ),
    );
  }
}
