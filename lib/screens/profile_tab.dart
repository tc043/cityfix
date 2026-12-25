import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notices.dart';
import '../data/outbox.dart';
import '../data/session.dart';
import '../data/settings.dart';
import '../texts/texts.dart';
import '../widgets/avatar.dart';
import '../widgets/messages.dart';
import '../widgets/refresh_button.dart';
import '../widgets/report_list.dart';
import '../widgets/staff_lines.dart';
import 'blocked_screen.dart';
import 'delete_account_screen.dart';
import 'edit_profile_screen.dart';
import 'notices_screen.dart';
import 'rules_screen.dart';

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
      title: Text(context.texts.profile),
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
    final texts = context.texts;
    final text = switch (waiting.length - refused.length) {
      0 => texts.canLogInAgain,
      final count => texts.reportsStayOnPhone(count),
    };
    if (await confirm(context, title: texts.askLogOut, text: text, action: texts.logOut)) {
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
                  if (account.role.isStaff) _Role(context.texts.role(account.role)),
                  OutlinedButton.icon(
                    onPressed: () => _open(context, const EditProfileScreen()),
                    icon: const Icon(Icons.edit),
                    label: Text(context.texts.editProfile),
                  ),
                ],
              ),
            ),
            const Divider(),
            ListTile(
              leading: Badge(isLabelVisible: unread > 0, child: const Icon(Icons.notifications)),
              title: Text(context.texts.notices),
              subtitle: Text(context.texts.newNotices(unread)),
              onTap: () => _open(context, const NoticesScreen()),
            ),
            const StaffLines(),
            const _Appearance(),
            const _Language(),
            if (!account.role.isStaff)
              ListTile(
                leading: const Icon(Icons.block),
                title: Text(context.texts.blockedPeople),
                onTap: () => _open(context, const BlockedScreen()),
              ),
            ListTile(
              leading: const Icon(Icons.policy_outlined),
              title: Text(context.texts.rules),
              onTap: () => Navigator.pushNamed(context, RulesScreen.address),
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: Text(context.texts.logOut),
              onTap: () => _logOut(context),
            ),
            ListTile(
              leading: const Icon(Icons.person_remove_outlined),
              title: Text(context.texts.deleteAccount),
              onTap: () => _open(context, const DeleteAccountScreen()),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(context.texts.yourReports, style: theme.textTheme.titleMedium),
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
      title: Text(context.texts.appearance),
      subtitle: Wrap(
        spacing: 8,
        children: [
          for (final (mode, name) in [
            (ThemeMode.system, context.texts.asThePhone),
            (ThemeMode.light, context.texts.light),
            (ThemeMode.dark, context.texts.dark),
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

/// One of those that there are, or that of the phone.
class _Language extends StatelessWidget {
  const _Language();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<Settings>();
    return ListTile(
      leading: const Icon(Icons.language),
      title: Text(context.texts.appLanguage),
      subtitle: Wrap(
        spacing: 8,
        children: [
          for (final (language, name) in [
            (null, context.texts.asThePhone),
            for (final locale in AppTexts.locales) (locale, AppTexts.of(locale).languageName),
          ])
            ChoiceChip(
              label: Text(name),
              selected: settings.language == language,
              onSelected: (_) => settings.language = language,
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
