import 'dart:async';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:provider/provider.dart';

import '../data/pager.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import '../widgets/avatar.dart';
import '../widgets/pager_page.dart';
import 'person_screen.dart';

/// Who can't log in. Only for admins.
class SuspendedScreen extends StatefulWidget {
  const SuspendedScreen({super.key});

  @override
  State<SuspendedScreen> createState() => _SuspendedScreenState();
}

class _SuspendedScreenState extends State<SuspendedScreen> {
  /// The server gives all of them at once.
  late final _pager = Pager<PersonDetails>(
    ask: (_) async => Page(await context.read<Session>().client.suspended(), null),
    idOf: (person) => person.account.id,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_pager.load());
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  Future<void> _open(PersonDetails person) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => PersonScreen(person.account.id)),
    );
    // They may be let back in by now.
    if (mounted) await _pager.load();
  }

  @override
  Widget build(BuildContext context) => PagerPage(
    _pager,
    title: context.texts.suspendedPeople,
    empty: context.texts.nobodySuspended,
    onRefresh: _pager.load,
    itemBuilder: (person) => ListTile(
      leading: Avatar(person.account),
      title: Text(person.account.name),
      subtitle: Text(person.suspended ?? '', maxLines: 3, overflow: TextOverflow.ellipsis),
      onTap: () => _open(person),
    ),
  );
}
