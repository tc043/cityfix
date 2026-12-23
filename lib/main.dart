import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/device.dart';
import 'data/local_store.dart';
import 'data/session.dart';

/// Nothing here may wait for the network: the app has to open without one.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  final store = await LocalStore.open();
  runApp(CityFixApp(session: Session(preferences), store: store, device: Device()));
}
