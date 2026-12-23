import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/device.dart';
import 'data/local_store.dart';
import 'data/notices.dart';
import 'data/outbox.dart';
import 'data/report_events.dart';
import 'data/session.dart';
import 'data/settings.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'theme.dart';

class CityFixApp extends StatefulWidget {
  const CityFixApp({
    super.key,
    required this.session,
    required this.store,
    required this.device,
    this.tiles,
  });

  final Session session;
  final LocalStore store;
  final Device device;

  /// Where the pictures of the map come from, if not from OpenStreetMap.
  final TileProvider? tiles;

  @override
  State<CityFixApp> createState() => _CityFixAppState();
}

class _CityFixAppState extends State<CityFixApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late bool _loggedIn;

  @override
  void initState() {
    super.initState();
    _loggedIn = widget.session.account != null;
    widget.session.addListener(_sessionChanged);
  }

  @override
  void dispose() {
    widget.session.removeListener(_sessionChanged);
    super.dispose();
  }

  /// Leaves no page of the last user open above the login.
  void _sessionChanged() {
    final loggedIn = widget.session.account != null;
    if (loggedIn == _loggedIn) return;
    _loggedIn = loggedIn;
    _navigator.currentState?.popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: widget.session),
      Provider.value(value: widget.store),
      Provider.value(value: widget.device),
      Provider.value(value: widget.tiles),
      ChangeNotifierProvider(create: (_) => Settings(widget.session.preferences)),
      ChangeNotifierProvider(create: (_) => ReportEvents()),
      ChangeNotifierProvider(create: (_) => Notices(widget.session)),
      ChangeNotifierProvider(
        create: (context) => Outbox(widget.session, widget.store, context.read<ReportEvents>()),
      ),
    ],
    builder: (context, _) => MaterialApp(
      title: 'CityFix',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigator,
      theme: cityFixTheme(Brightness.light),
      darkTheme: cityFixTheme(Brightness.dark),
      themeMode: context.select((Settings settings) => settings.themeMode),
      home: context.select((Session session) => session.account != null)
          ? const HomeScreen()
          : const LoginScreen(),
    ),
  );
}
