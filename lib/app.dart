import 'dart:async';
import 'dart:ui';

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

class _CityFixAppState extends State<CityFixApp> with WidgetsBindingObserver {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  var _navigator = GlobalKey<NavigatorState>();
  String? _owner;
  bool _inFront = true;

  // What starts to work when the app does, and not when a page first needs it.
  late final Settings _settings;
  late final ReportEvents _events;
  late final Notices _notices;
  late final Outbox _outbox;

  @override
  void initState() {
    super.initState();
    final CityFixApp(:session, :store) = widget;
    _owner = store.owner = session.owner;
    session.addListener(_sessionChanged);
    WidgetsBinding.instance.addObserver(this);
    _settings = Settings(session.preferences);
    _events = ReportEvents();
    _notices = Notices(session);
    _outbox = Outbox(session, store, _events);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.session.removeListener(_sessionChanged);
    _outbox.dispose();
    _notices.dispose();
    _events.dispose();
    _settings.dispose();
    super.dispose();
  }

  /// Another user, or none, gets a new navigator, so that no page, dialog or menu of the last one
  /// stays open. Nothing happens to it for any other reason: a form would lose what is in it.
  void _sessionChanged() {
    final owner = widget.session.owner;
    if (owner == _owner) return;
    setState(() {
      _owner = widget.store.owner = owner;
      _navigator = GlobalKey();
    });
    if (owner != null) return;
    _messenger.currentState?.clearSnackBars();
    if (widget.session.expired) {
      _messenger.currentState?.showSnackBar(const SnackBar(content: Text('Please log in again')));
    }
  }

  /// While nobody looked, the role of the user may have changed, or the network come back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final inFront = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (inFront == _inFront) return;
    _inFront = inFront;
    if (!inFront) return;
    unawaited(widget.session.refresh());
    unawaited(_outbox.sendWaiting());
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: widget.session),
      Provider.value(value: widget.store),
      Provider.value(value: widget.device),
      Provider.value(value: widget.tiles),
      ChangeNotifierProvider.value(value: _settings),
      ChangeNotifierProvider.value(value: _events),
      ChangeNotifierProvider.value(value: _notices),
      ChangeNotifierProvider.value(value: _outbox),
    ],
    builder: (context, _) => MaterialApp(
      title: 'CityFix',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigator,
      scaffoldMessengerKey: _messenger,
      theme: cityFixTheme(Brightness.light),
      darkTheme: cityFixTheme(Brightness.dark),
      // With a mouse as well, one can pull down to load again.
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: PointerDeviceKind.values.toSet(),
      ),
      themeMode: context.select((Settings settings) => settings.themeMode),
      home: _owner == null ? const LoginScreen() : const HomeScreen(),
    ),
  );
}
