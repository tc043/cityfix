import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/session.dart';

/// The picture of a person, or the first letter of the name.
class Avatar extends StatelessWidget {
  const Avatar(this.person, {super.key, this.radius = 18});

  final Person person;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final path = person.avatar;
    final name = person.name.trim();
    return CircleAvatar(
      radius: radius,
      foregroundImage: path == null
          ? null
          : NetworkImage('${context.read<Session>().client.photoUrl(path)}'),
      onForegroundImageError: path == null ? null : (_, _) {},
      child: Text(
        name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: TextStyle(fontSize: radius * 0.9),
      ),
    );
  }
}
