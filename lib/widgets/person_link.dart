import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/session.dart';
import '../screens/person_screen.dart';
import '../texts/texts.dart';

/// The name or the picture of who wrote something. Admins can tap it to see who that is, unless it
/// is one of the staff. For everyone else it is only the [child].
class PersonLink extends StatelessWidget {
  const PersonLink(this.person, {super.key, this.isPicture = false, required this.child});

  final Person person;

  /// Whether the name next to it is a link too. Then a screen reader and the keyboard need no
  /// second one.
  final bool isPicture;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final role = context.select((Session session) => session.account?.role);
    if (role != Role.admin || person.isStaff) return child;
    final link = InkWell(
      borderRadius: BorderRadius.circular(isPicture ? 100 : 4),
      excludeFromSemantics: isPicture,
      canRequestFocus: !isPicture,
      onTap: () =>
          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => PersonScreen(person.id))),
      child: child,
    );
    if (isPicture) return link;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Tooltip(message: context.texts.about(person.name), child: link),
      ),
    );
  }
}
