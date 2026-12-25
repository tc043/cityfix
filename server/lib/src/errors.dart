import 'package:cityfix_shared/cityfix_shared.dart';

/// What the user did can't be done. [message] is for them, in their language.
class Refused implements Exception {
  const Refused(this.statusCode, this.message, {this.field});

  const Refused.invalid(this.message, {this.field}) : statusCode = 400;

  /// Something that no app sends. So [what] is for whoever writes one, and not translated.
  Refused.wrong(String what, {this.field}) : statusCode = 400, message = ((_) => what);
  Refused.loggedOut() : this(401, (t) => t.logInAgain);
  Refused.notAllowed() : this(403, (t) => t.notAllowed);
  Refused.busy() : this(503, (t) => t.busy);

  final int statusCode;
  final Words message;
  final String? field;
}

/// The program can't go on. [message] is for who runs the server.
class Problem implements Exception {
  const Problem(this.message);

  final String message;

  @override
  String toString() => message;
}
