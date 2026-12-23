import 'package:shared_preferences/shared_preferences.dart';

import 'no_store.dart' if (dart.library.io) 'sqlite_store.dart' as platform;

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
