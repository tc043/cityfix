import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/session.dart';
import '../texts/texts.dart';
import '../widgets/forms.dart';
import '../widgets/password_field.dart';
import '../widgets/photo_field.dart';

/// Makes an account.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> with FormSender {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordNode = FocusNode();
  Uint8List? _photo;

  @override
  Set<String> get fields => const {'name', 'email', 'password'};

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _passwordNode.dispose();
    super.dispose();
  }

  Future<void> _register() => submit(() async {
    final session = context.read<Session>();
    final messenger = ScaffoldMessenger.of(context);
    final client = await session.register(
      name: _name.text,
      email: _email.text,
      password: _password.text,
    );
    if (client == null) return;
    keepPassword();
    // The app closes this page now, so nothing below may need it.
    final photo = _photo;
    if (photo == null) return;
    try {
      // Not with the client of the session: by now, that may be the one of another user.
      session.accountChanged(await client.setAvatar(photo));
    } on Exception {
      if (session.client != client) return;
      messenger.showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 8),
          content: Text(
            'Your account is ready, but your photo could not be stored. You can add it in your '
            'profile.',
          ),
        ),
      );
    }
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Register')),
    body: FormBody(
      form: form,
      children: [
        ListenableBuilder(
          listenable: _name,
          builder: (_, _) => PhotoField(
            person: Person(id: '', name: _name.text),
            photo: _photo,
            onChanged: (photo) => setState(() => _photo = photo),
          ),
        ),
        NameField(
          controller: _name,
          refused: () => refused('name'),
          onChanged: (_) => changed('name'),
          action: TextInputAction.next,
        ),
        TextFormField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newUsername, AutofillHints.email],
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          validator: (text) => checkEmail(text!)?.call(context.texts) ?? refused('email'),
          onChanged: (_) => changed('email'),
          onFieldSubmitted: (_) => _passwordNode.requestFocus(),
          decoration: const InputDecoration(labelText: 'Email', errorMaxLines: 6),
        ),
        NewPasswordFields(
          controller: _password,
          focusNode: _passwordNode,
          refused: () => refused('password'),
          onChanged: (_) => changed('password'),
          onSubmitted: _register,
        ),
        if (problem case final problem?) FormProblem(problem),
        SubmitButton('Register', busy: busy, onPressed: _register),
      ],
    ),
  );
}
