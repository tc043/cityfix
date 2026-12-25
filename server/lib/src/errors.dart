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

/// Why somebody did something, as they entered it at [field], or null if there is nothing and it is
/// not [needed].
String? reasonIn(String? text, {required String field, required bool needed}) {
  final reason = (text ?? '').trim();
  if (reason.isEmpty && !needed) return null;
  if (checkReason(reason) case final problem?) throw Refused.invalid(problem, field: field);
  return reason;
}

/// The program can't go on. [message] is for who runs the server.
class Problem implements Exception {
  const Problem(this.message);

  final String message;

  @override
  String toString() => message;
}
