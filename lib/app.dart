import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart';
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
import 'texts/texts.dart';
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

  /// Who is logged in, and whose pages are open. They differ while the login is above the pages.
  String? _owner;
  String? _pagesOf;
  Route<void>? _login;
  late final AppLifecycleListener _lifecycle;

  // What starts to work when the app does, and not when a page first needs it.
  late final Settings _settings;
  late final ReportEvents _events;
  late final Notices _notices;
  late final Outbox _outbox;

  @override
  void initState() {
    super.initState();
    final CityFixApp(:session, :store) = widget;
    _pagesOf = _owner = store.owner = session.owner;
    session.addListener(_sessionChanged);
    _lifecycle = AppLifecycleListener(onShow: _shown);
    _settings = Settings(session.preferences)..addListener(_tellLanguage);
    WidgetsBinding.instance.addObserver(this);
    _tellLanguage();
    _events = ReportEvents();
    _notices = Notices(session, _events);
    _outbox = Outbox(session, store, _events);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lifecycle.dispose();
    widget.session.removeListener(_sessionChanged);
    _outbox.dispose();
    _notices.dispose();
    _events.dispose();
    _settings.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) => _tellLanguage();

  /// The server answers in the language that the app is in.
  void _tellLanguage() {
    final phone = WidgetsBinding.instance.platformDispatcher.locales;
    final locale = _settings.language ?? basicLocaleListResolution(phone, AppTexts.locales);
    widget.session.language = locale.languageCode;
  }

  /// Another user, or none, gets a new navigator, so that no page, dialog or menu of the last one
  /// stays open. Nothing happens to it for any other reason: a form would lose what is in it. So if
  /// it was the server that ended the session, the login opens above the pages, and whoever comes
  /// back finds them as they were.
  void _sessionChanged() {
    final CityFixApp(:session, :store) = widget;
    final owner = session.owner;
    if (owner == _owner) return;
    _owner = store.owner = owner;
    _messenger.currentState?.clearSnackBars();
    if (session.expired) {
      if (_messenger.currentState case final messenger?) {
        messenger.showSnackBar(SnackBar(content: Text(messenger.context.texts.logInAgain)));
      }
    }
    // There is none before the first frame of a new user.
    final navigator = _navigator.currentState;
    if (session.expired && navigator != null) {
      unawaited(navigator.push(_login = MaterialPageRoute(builder: (_) => const _LoginAbove())));
    } else if (owner != null && owner == _pagesOf) {
      navigator!
        ..popUntil((route) => route == _login)
        ..pop();
      _events.changed();
    } else {
      setState(() {
        _pagesOf = owner;
        _navigator = GlobalKey();
      });
    }
  }

  /// While nobody looked, the role of the user may have changed, or the network come back.
  void _shown() {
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
      locale: context.select((Settings settings) => settings.language),
      supportedLocales: AppTexts.locales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: cityFixTheme(Brightness.light),
      darkTheme: cityFixTheme(Brightness.dark),
      // With a mouse as well, one can pull down to load again.
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: PointerDeviceKind.values.toSet(),
      ),
      themeMode: context.select((Settings settings) => settings.themeMode),
      home: _pagesOf == null ? const LoginScreen() : const HomeScreen(),
    ),
  );
}

/// The login above the pages of the last user. Going back does not lead to them, but out of the
/// app, as from any other login.
class _LoginAbove extends StatelessWidget {
  const _LoginAbove();

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) unawaited(SystemNavigator.pop());
    },
    child: const LoginScreen(),
  );
}
