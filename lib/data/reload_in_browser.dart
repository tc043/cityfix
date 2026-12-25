import 'dart:js_interop';

@JS('location.reload')
external void _reload();

/// Loads the page in the browser again, and the app with it.
void Function()? get reload =>
    () => _reload();
