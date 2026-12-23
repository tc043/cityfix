import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/device.dart';
import 'data/local_store.dart';
import 'data/preferences.dart';
import 'data/session.dart';

/// Nothing here may wait for the network: the app has to open without one.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final (preferences, store) = await (openPreferences(), LocalStore.open()).wait;
  runApp(CityFixApp(session: Session(preferences), store: store, device: Device()));
}
