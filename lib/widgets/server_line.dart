import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/server_address.dart';
import '../data/session.dart';
import 'forms.dart';

/// Which server the app talks to, and a way to another one.
class ServerLine extends StatelessWidget {
  const ServerLine({super.key, required this.enabled});

  final bool enabled;

  Future<void> _change(BuildContext context) async {
    final session = context.read<Session>();
    final server = await showDialog<Uri>(
      context: context,
      builder: (_) => _ServerDialog(session: session),
    );
    if (server != null) await session.changeServer(server);
  }

  @override
  Widget build(BuildContext context) {
    final server = context.select((Session session) => session.server);
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Server: $server', style: Theme.of(context).textTheme.bodySmall),
        TextButton(onPressed: enabled ? () => _change(context) : null, child: const Text('Change')),
      ],
    );
  }
}

/// Closes with the address once CityFix has answered there.
class _ServerDialog extends StatefulWidget {
  const _ServerDialog({required this.session});

  final Session session;

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> with FormSender {
  late final _address = TextEditingController(text: '${widget.session.server}')
    // Typing replaces it.
    ..selection = TextSelection(baseOffset: 0, extentOffset: '${widget.session.server}'.length);

  @override
  Set<String> get fields => const {'address'};

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _find() => submit(() async {
    final server = parseServer(_address.text)!;
    close(await findServer(server, client: widget.session.httpClient));
  });

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Server'),
    content: Form(
      key: form,
      child: TextFormField(
        controller: _address,
        autofocus: true,
        autocorrect: false,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        validator: (text) => checkServer(text!) ?? refused('address'),
        onChanged: (_) => changed('address'),
        onFieldSubmitted: (_) => _find(),
        decoration: const InputDecoration(
          labelText: 'Address',
          helperText: 'Whoever runs the server knows it.',
          helperMaxLines: 3,
          errorMaxLines: 6,
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      SubmitButton('Use this server', busy: busy, onPressed: _find),
    ],
  );
}
