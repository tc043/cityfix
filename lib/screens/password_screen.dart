import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/session.dart';
import '../texts/texts.dart';
import '../widgets/forms.dart';
import '../widgets/messages.dart';
import '../widgets/password_field.dart';

/// Changes the password.
class PasswordScreen extends StatefulWidget {
  const PasswordScreen({super.key});

  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> with FormSender {
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _passwordNode = FocusNode();

  @override
  Set<String> get fields => const {'current', 'password'};

  bool get _unsaved => _current.text.isNotEmpty || _password.text.isNotEmpty;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _passwordNode.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_unsaved) return;
    await submit(() async {
      final client = context.read<Session>().client;
      await client.changePassword(current: _current.text, password: _password.text);
      if (!mounted) return;
      keepPassword();
      showMessage(context, context.texts.passwordChanged);
      close();
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_current, _password]),
    builder: (context, _) => UnsavedGuard(
      unsaved: _unsaved,
      child: Scaffold(
        appBar: AppBar(title: Text(context.texts.changePassword)),
        body: FormBody(
          form: form,
          children: [
            PasswordField(
              controller: _current,
              label: context.texts.currentPassword,
              validator: (text) =>
                  text!.isEmpty ? context.texts.enterCurrentPassword : refused('current'),
              onChanged: (_) => changed('current'),
              next: _passwordNode,
            ),
            NewPasswordFields(
              controller: _password,
              label: context.texts.newPassword,
              focusNode: _passwordNode,
              refused: () => refused('password'),
              onChanged: (_) => changed('password'),
              onSubmitted: _save,
            ),
            Text(context.texts.othersWillLogOut),
            if (problem case final problem?) FormProblem(problem),
            SubmitButton(
              context.texts.changePassword,
              busy: busy,
              onPressed: _unsaved ? _save : null,
            ),
          ],
        ),
      ),
    ),
  );
}
