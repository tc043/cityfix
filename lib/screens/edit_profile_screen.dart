import 'dart:typed_data';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/report_events.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import '../widgets/forms.dart';
import '../widgets/photo_field.dart';
import 'password_screen.dart';

/// Changes the name, the picture and the password.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> with FormSender {
  /// The account as this page last saw it. The session has none any more once the user is logged
  /// out, which can happen while this page is open.
  late Account _account = context.read<Session>().account!;
  late final _name = TextEditingController(text: _account.name);
  Uint8List? _photo;
  bool _removed = false;

  @override
  Set<String> get fields => const {'name'};

  bool get _unsaved =>
      _name.text.trim() != _account.name || _photo != null || _removed && _account.avatar != null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_unsaved) return;
    await submit(() async {
      final session = context.read<Session>();
      final client = session.client;
      final name = _name.text.trim();
      final photo = _photo;
      final events = context.read<ReportEvents>();
      void keep(Account account) {
        session.accountChanged(_account = account);
        // The lists show the name and the picture.
        events.changed();
      }

      if (name != _account.name) keep(await client.rename(name));
      if (photo != null) {
        keep(await client.setAvatar(photo));
      } else if (_removed && _account.avatar != null) {
        keep(await client.removeAvatar());
      }
      close();
    });
  }

  void _setPhoto(Uint8List? photo) => setState(() {
    _photo = photo;
    _removed = photo == null;
  });

  void _changePassword() =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PasswordScreen()));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _name,
    builder: (context, _) => UnsavedGuard(
      unsaved: _unsaved,
      child: Scaffold(
        appBar: AppBar(title: Text(context.texts.editProfile)),
        body: FormBody(
          form: form,
          children: [
            PhotoField(
              person: Person(
                id: _account.id,
                name: _name.text,
                avatar: _removed ? null : _account.avatar,
              ),
              photo: _photo,
              onChanged: _setPhoto,
            ),
            NameField(
              controller: _name,
              refused: () => refused('name'),
              onChanged: (_) => changed('name'),
              action: TextInputAction.done,
              onSubmitted: _save,
            ),
            if (problem case final problem?) FormProblem(problem),
            SubmitButton(context.texts.save, busy: busy, onPressed: _unsaved ? _save : null),
            const Divider(),
            OutlinedButton.icon(
              onPressed: busy ? null : _changePassword,
              icon: const Icon(Icons.password),
              label: Text(context.texts.changePassword),
            ),
          ],
        ),
      ),
    ),
  );
}
