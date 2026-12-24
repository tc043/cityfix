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
  const Refused.busy()
    : statusCode = 503,
      message = 'CityFix is very busy. Please try again in a minute.',
      field = null;

  final int statusCode;
  final String message;
  final String? field;
}

/// The program can't go on. [message] is for who runs the server.
class Problem implements Exception {
  const Problem(this.message);

  final String message;

  @override
  String toString() => message;
}
