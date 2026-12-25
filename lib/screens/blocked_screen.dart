import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/report_events.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import '../widgets/avatar.dart';
import '../widgets/content_width.dart';
import '../widgets/messages.dart';
import '../widgets/more_menu.dart';
import '../widgets/problem.dart';

/// The people whom the user has blocked, and a way to take that back.
class BlockedScreen extends StatefulWidget {
  const BlockedScreen({super.key});

  @override
  State<BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<BlockedScreen> {
  /// Null until they are loaded.
  List<Person>? _people;
  Object? _error;

  /// Those who are being unblocked.
  final _leaving = <String>{};

  late final ReportEvents _events;

  @override
  void initState() {
    super.initState();
    _events = context.read<ReportEvents>()..addListener(_reportChanged);
    _load();
  }

  @override
  void dispose() {
    _events.removeListener(_reportChanged);
    super.dispose();
  }

  /// The user has logged in again, or the network is back.
  void _reportChanged() {
    if (_error != null) _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final people = await context.read<Session>().client.blocked();
      if (mounted) setState(() => _people = people);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _unblock(Person person) async {
    setState(() => _leaving.add(person.id));
    try {
      await setBlocked(context, person, on: false);
      _events.changed();
      _people!.remove(person);
      if (mounted) showMessage(context, context.texts.isUnblocked(person.name));
    } on Exception catch (error) {
      if (mounted) showMessage(context, describeError(context.texts, error), isError: true);
    }
    _leaving.remove(person.id);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.texts.blockedPeople)),
    body: SafeArea(
      top: false,
      child: switch ((_people, _error)) {
        (_, final error?) => Problem(error, onRetry: _load),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final people?, _) when people.isEmpty => Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Text(context.texts.nobodyBlocked, textAlign: TextAlign.center),
          ),
        ),
        (final people?, _) => LayoutBuilder(
          builder: (context, constraints) => ListView.builder(
            padding: EdgeInsets.symmetric(horizontal: sideSpace(constraints.maxWidth), vertical: 8),
            itemCount: people.length,
            itemBuilder: (context, index) => _line(people[index]),
          ),
        ),
      },
    ),
  );

  Widget _line(Person person) => ListTile(
    leading: Avatar(person),
    title: Text(person.name, maxLines: 3, overflow: TextOverflow.ellipsis),
    trailing: TextButton(
      onPressed: _leaving.contains(person.id) ? null : () => _unblock(person),
      child: Text(
        context.texts.unblock,
        semanticsLabel: context.texts.unblockSomebody(person.name),
      ),
    ),
  );
}
