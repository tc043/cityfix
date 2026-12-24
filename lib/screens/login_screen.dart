import 'dart:math';

import 'package:cityfix_shared/cityfix_shared.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/session.dart';
import '../texts/texts.dart';
import '../widgets/forms.dart';
import '../widgets/password_field.dart';
import '../widgets/server_line.dart';
import 'register_screen.dart';

/// Logs in, and leads to [RegisterScreen] and to another server.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with FormSender {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordNode = FocusNode();

  @override
  Set<String> get fields => const {'email', 'password'};

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordNode.dispose();
    super.dispose();
  }

  Future<void> _login() => submit(() async {
    await context.read<Session>().login(email: _email.text, password: _password.text);
    // The app shows the home page now, and this one is about to go.
    keepPassword();
  });

  void _forgot() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Forgot your password?'),
      content: const Text(
        'CityFix sends no email. Please ask whoever runs your CityFix server for a new password.',
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
    ),
  );

  void _register() =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const RegisterScreen()));

  @override
  Widget build(BuildContext context) => Scaffold(
    body: FormBody(
      form: form,
      alignment: Alignment.center,
      children: [
        const Center(child: _Logo()),
        TextFormField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.username, AutofillHints.email],
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          validator: (text) => checkEmail(text!)?.call(context.texts) ?? refused('email'),
          onChanged: (_) => changed('email'),
          onFieldSubmitted: (_) => _passwordNode.requestFocus(),
          decoration: const InputDecoration(labelText: 'Email', errorMaxLines: 6),
        ),
        PasswordField(
          controller: _password,
          focusNode: _passwordNode,
          validator: (text) => text!.isEmpty ? 'Please enter your password' : refused('password'),
          onChanged: (_) => changed('password'),
          onSubmitted: _login,
        ),
        if (problem case final problem?) FormProblem(problem),
        SubmitButton('Log in', busy: busy, onPressed: _login),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(onPressed: busy ? null : _register, child: const Text('Register')),
            TextButton(onPressed: _forgot, child: const Text('Forgot your password?')),
          ],
        ),
        // The app for browsers comes from its server, and a browser lets it talk to no other.
        if (!kIsWeb) ServerLine(enabled: !busy),
      ],
    ),
  );
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    final height = min(160.0, MediaQuery.sizeOf(context).height / 4);
    final width = height * 1.5;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.asset(
        'assets/images/logo.png',
        width: width,
        height: height,
        // The picture is only the middle 600 pixels of the file. Around it, there is nothing.
        fit: BoxFit.none,
        scale: 600 / width,
        semanticLabel: 'CityFix',
      ),
    );
  }
}
