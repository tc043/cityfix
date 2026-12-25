import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/session.dart';
import '../texts/texts.dart';
import '../widgets/content_width.dart';
import '../widgets/messages.dart';

/// What belongs on CityFix, what it keeps about people, and whom to ask. It needs no login.
class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

  /// Where to find it in a browser.
  static const address = '/about';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.texts.rules)),
    body: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxContentWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                for (final (:title, :text) in context.texts.rulesText) ...[
                  _Title(title),
                  for (final part in text) Text(part),
                ],
                _Title(context.texts.questions),
                const _Contact(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

/// How to reach whoever runs the server, as they say it themselves.
class _Contact extends StatefulWidget {
  const _Contact();

  @override
  State<_Contact> createState() => _ContactState();
}

class _ContactState extends State<_Contact> {
  About? _about;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final about = await context.read<Session>().client.about();
      if (mounted) setState(() => _about = about);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) => switch ((_about, _error)) {
    (About(:final contact?), _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(context.texts.askTheOperator),
        // In browsers, a screen reader finds the text only in the label.
        Semantics(label: contact, child: SelectableText(contact)),
      ],
    ),
    (_?, _) => Text(context.texts.askWhoGaveAddress),
    (null, final error?) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(describeError(context.texts, error)),
        TextButton(onPressed: _load, child: Text(context.texts.tryAgain)),
      ],
    ),
    _ => const Center(child: CircularProgressIndicator()),
  };
}
