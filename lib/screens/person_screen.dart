import 'dart:async';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/report_events.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import '../widgets/ask_why.dart';
import '../widgets/avatar.dart';
import '../widgets/forms.dart';
import '../widgets/messages.dart';
import '../widgets/problem.dart';

/// Who somebody is, and whether they can log in. Only for admins.
class PersonScreen extends StatefulWidget {
  const PersonScreen(this.id, {super.key});

  final String id;

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  PersonDetails? _person;
  Object? _error;
  bool _busy = false;

  late final ReportEvents _events;

  Session get _session => context.read();

  @override
  void initState() {
    super.initState();
    _events = context.read<ReportEvents>()..addListener(_reportChanged);
    unawaited(_load());
  }

  @override
  void dispose() {
    _events.removeListener(_reportChanged);
    super.dispose();
  }

  /// The user has logged in again, or the network is back.
  void _reportChanged() {
    if (_error != null) unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _person = _error = null);
    PersonDetails? person;
    Object? failure;
    try {
      person = await _session.client.person(widget.id);
    } on Exception catch (error) {
      failure = error;
    }
    if (!mounted) return;
    setState(() {
      _person = person;
      _error = failure;
    });
  }

  /// Does one thing at a time, and shows them as they are then.
  Future<void> _change(Future<void> Function(Session session) change) async {
    final session = _session;
    setState(() => _busy = true);
    try {
      // Its client is a new one if the user has to log in again while the question is open.
      await change(session);
    } on Exception catch (error) {
      if (!mounted) return;
      showMessage(context, describeError(context.texts, error), isError: true);
      // They are gone or one of the staff by now, or the user is no admin any more.
      if (error case ApiException(statusCode: 403 || 404)) {
        unawaited(session.refresh());
        unawaited(_load());
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _suspend(Account account) => _change((session) async {
    final events = context.read<ReportEvents>();
    await askWhy(
      context,
      title: context.texts.suspendQuestion(account.name),
      about: [Text(context.texts.suspendText)],
      action: context.texts.suspend,
      option: context.texts.alsoDeleteAll,
      send: (reason, {required option}) async {
        final person = await session.client.suspend(account.id, reason: reason!, removeAll: option);
        if (mounted) setState(() => _person = person);
        // Their votes are gone, and maybe their reports.
        events.changed();
      },
    );
  });

  Future<void> _letBackIn() => _change((session) async {
    final person = await session.client.unsuspend(widget.id);
    if (mounted) setState(() => _person = person);
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.texts.aboutPerson)),
    body: switch ((_person, _error)) {
      (final person?, _) => _buildPerson(person),
      (_, final error?) => Problem(error, onRetry: _load),
      _ => const Center(child: CircularProgressIndicator()),
    },
  );

  Widget _buildPerson(PersonDetails person) {
    final PersonDetails(:account, :suspended) = person;
    final theme = Theme.of(context);
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              spacing: 12,
              children: [
                Avatar(account, radius: 48),
                Text(account.name, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
                // In browsers, a screen reader finds the text only in the label.
                Semantics(
                  label: account.email,
                  child: SelectableText(account.email, textAlign: TextAlign.center),
                ),
                Text(
                  context.texts.registeredOn(fullTime(context.texts, account.createdAt)),
                  textAlign: TextAlign.center,
                ),
                Text(
                  context.texts.hasWritten(person.reports, person.comments),
                  textAlign: TextAlign.center,
                ),
                if (suspended != null) ...[
                  FormProblem(context.texts.suspendedBecause(suspended)),
                  FilledButton.tonal(
                    onPressed: _busy ? null : _letBackIn,
                    child: Text(context.texts.letBackIn),
                  ),
                ] else if (account.role.isStaff)
                  Text(context.texts.cantSuspendStaff, textAlign: TextAlign.center)
                else
                  FilledButton.tonal(
                    onPressed: _busy ? null : () => _suspend(account),
                    child: Text(context.texts.suspend),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
