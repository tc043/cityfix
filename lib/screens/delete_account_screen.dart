import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/outbox.dart';
import '../data/session.dart';
import '../texts/texts.dart';
import '../widgets/forms.dart';
import '../widgets/password_field.dart';

/// Deletes the account of the user, after it has said what goes with it.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> with FormSender {
  final _password = TextEditingController();

  @override
  Set<String> get fields => const {'password'};

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() => submit(() async {
    final session = context.read<Session>();
    final outbox = context.read<Outbox>();
    final messenger = ScaffoldMessenger.of(context);
    final owner = session.owner!;
    await session.removeAccount(_password.text);
    // The app shows the login now, and this page is gone.
    outbox.forget(owner);
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(messenger.context.texts.accountDeleted),
      ),
    );
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final role = context.select((Session session) => session.account?.role);
    final waiting = context.select((Outbox outbox) => outbox.waiting.length);
    return PopScope(
      // While the server is at it, nobody can change their mind.
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: Text(context.texts.deleteAccount)),
        body: FormBody(
          form: form,
          children: [
            Text(context.texts.deletesAllYouWrote),
            if (role?.isStaff ?? false) Text(context.texts.staffWorkStays),
            if (waiting > 0) Text(context.texts.waitingGoToo(waiting)),
            Text(context.texts.cantBeUndone, style: const TextStyle(fontWeight: FontWeight.bold)),
            PasswordField(
              controller: _password,
              validator: (text) =>
                  text!.isEmpty ? context.texts.enterPassword : refused('password'),
              onChanged: (_) => changed('password'),
            ),
            if (problem case final problem?) FormProblem(problem),
            FilledButtonTheme(
              data: FilledButtonThemeData(
                style: FilledButton.styleFrom(
                  backgroundColor: colors.error,
                  foregroundColor: colors.onError,
                ),
              ),
              child: SubmitButton(context.texts.deleteAccount, busy: busy, onPressed: _delete),
            ),
          ],
        ),
      ),
    );
  }
}
