import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notices.dart';
import '../data/session.dart';
import '../screens/flagged_screen.dart';
import '../screens/suspended_screen.dart';
import '../texts/texts.dart';

/// What moderators and admins find in their profile, and nobody else.
class StaffLines extends StatelessWidget {
  const StaffLines({super.key});

  @override
  Widget build(BuildContext context) {
    final role = context.select((Session session) => session.account?.role);
    if (role == null || !role.isStaff) return const SizedBox.shrink();
    final flagged = context.select((Notices notices) => notices.flagged);
    void open(Widget page) =>
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    return Column(
      children: [
        ListTile(
          leading: Badge(isLabelVisible: flagged > 0, child: const Icon(Icons.flag)),
          title: Text(context.texts.reportedToStaff),
          subtitle: Text(context.texts.toLookAt(flagged)),
          onTap: () => open(const FlaggedScreen()),
        ),
        if (role == Role.admin)
          ListTile(
            leading: const Icon(Icons.person_off),
            title: Text(context.texts.suspendedPeople),
            onTap: () => open(const SuspendedScreen()),
          ),
      ],
    );
  }
}
