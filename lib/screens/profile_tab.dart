import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notices.dart';
import '../data/outbox.dart';
import '../data/session.dart';
import '../data/settings.dart';
import '../widgets/avatar.dart';
import '../widgets/messages.dart';
import '../widgets/refresh_button.dart';
import '../widgets/report_list.dart';
import 'edit_profile_screen.dart';
import 'notices_screen.dart';

/// The account, the settings and the user's own reports.
class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  final _indicator = GlobalKey<RefreshIndicatorState>();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Profile'),
      actions: [RefreshButton(onPressed: () => _indicator.currentState?.show())],
    ),
    body: ReportList(indicator: _indicator, mine: true, header: const _Header()),
  );
}

class _Header extends StatelessWidget {
  const _Header();

  Future<void> _logOut(BuildContext context) async {
    final session = context.read<Session>();
    final Outbox(:waiting, :refused) = context.read();
    final text = switch (waiting.length - refused.length) {
      0 => 'You can log in again at any time.',
      1 =>
        'One of your reports is not sent yet. It stays on this phone until you log in here again.',
      final count =>
        '$count of your reports are not sent yet. They stay on this phone until you log in here '
            'again.',
    };
    if (await confirm(context, title: 'Log out?', text: text, action: 'Log out')) {
      await session.logout();
    }
  }

  void _open(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final account = context.select((Session session) => session.account);
    // The user has just logged out, and this page is about to go.
    if (account == null) return const SizedBox.shrink();
    final unread = context.select((Notices notices) => notices.unread);
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                spacing: 8,
                children: [
                  Avatar(account, radius: 48),
                  Text(
                    account.name,
                    style: theme.textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  Text(
                    account.email,
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                  if (account.role.isStaff)
                    _Role(account.role == Role.admin ? 'Admin' : 'Moderator'),
                  OutlinedButton.icon(
                    onPressed: () => _open(context, const EditProfileScreen()),
                    icon: const Icon(Icons.edit),
                    label: const Text('Edit profile'),
                  ),
                ],
              ),
            ),
            const Divider(),
            ListTile(
              leading: Badge(isLabelVisible: unread > 0, child: const Icon(Icons.notifications)),
              title: const Text('Notices'),
              subtitle: Text(unread == 0 ? 'Nothing new' : '$unread new'),
              onTap: () => _open(context, const NoticesScreen()),
            ),
            const _Appearance(),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Log out'),
              onTap: () => _logOut(context),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Your reports', style: theme.textTheme.titleMedium),
            ),
          ],
        ),
      ),
    );
  }
}

/// Light, dark, or as the phone is.
class _Appearance extends StatelessWidget {
  const _Appearance();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<Settings>();
    return ListTile(
      leading: const Icon(Icons.dark_mode),
      title: const Text('Appearance'),
      subtitle: Wrap(
        spacing: 8,
        children: [
          for (final (mode, name) in const [
            (ThemeMode.system, 'System'),
            (ThemeMode.light, 'Light'),
            (ThemeMode.dark, 'Dark'),
          ])
            ChoiceChip(
              label: Text(name),
              selected: settings.themeMode == mode,
              onSelected: (_) => settings.themeMode = mode,
            ),
        ],
      ),
    );
  }
}

class _Role extends StatelessWidget {
  const _Role(this.name);

  final String name;

  /// To a screen reader, a [Chip] is something to choose.
  @override
  Widget build(BuildContext context) => Semantics(
    label: name,
    excludeSemantics: true,
    child: Chip(avatar: const Icon(Icons.verified_user), label: Text(name)),
  );
}
