/// What the user did can't be done. [message] is in words for them.
class Refused implements Exception {
  const Refused(this.statusCode, this.message, {this.field});

  const Refused.invalid(this.message, {this.field}) : statusCode = 400;
  const Refused.loggedOut() : statusCode = 401, message = 'Please log in again', field = null;
  const Refused.notAllowed() : statusCode = 403, message = "You can't do that", field = null;
  const Refused.missing(String what)
    : statusCode = 404,
      message = 'This $what is no longer there',
      field = null;

  final int statusCode;
  final String message;
  final String? field;
}
