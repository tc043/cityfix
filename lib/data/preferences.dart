import 'package:shared_preferences/shared_preferences.dart';

import 'no_store.dart' if (dart.library.io) 'sqlite_store.dart' as platform;

extension Texts on SharedPreferences {
  /// A text that is kept. Null too if something else is kept there: that must not stop the app.
  String? text(String key) => switch (get(key)) {
    final String text => text,
    _ => null,
  };
}

/// Opens the preferences, or new ones if they are broken: Linux and Windows keep them in a file,
/// and the power may go while it is written.
Future<SharedPreferences> openPreferences() async {
  try {
    return await SharedPreferences.getInstance();
  } on Object {
    await platform.putAside('shared_preferences.json');
    return SharedPreferences.getInstance();
  }
}
