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
import 'screens/addresses.dart';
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
  var _home = GlobalKey<HomeScreenState>();

  /// Who is logged in, and whose pages are open. They differ while the login is above the pages.
  String? _owner;
  String? _pagesOf;
  Route<void>? _login;

  /// The address that somebody opened in the browser while nobody was logged in, or before. Whoever
  /// logs in goes there, but nobody after them.
  String? _wanted;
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
    _wanted = knownAddress(WidgetsBinding.instance.platformDispatcher.defaultRouteName);
    session.addListener(_sessionChanged);
    _lifecycle = AppLifecycleListener(onShow: _shown);
    _settings = Settings(session.preferences)..addListener(_tellLanguage);
    WidgetsBinding.instance.addObserver(this);
    _tellLanguage();
    _events = ReportEvents();
    _notices = Notices(session, _events);
    _outbox = Outbox(session, store, _events);
    _clearRemoved();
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
  /// stays open, and no address in the browser says what it was. Nothing happens to it for any other
  /// reason: a form would lose what is in it. So if it was the server that ended the session, the
  /// login opens above the pages, and whoever comes back finds them as they were.
  void _sessionChanged() {
    final CityFixApp(:session, :store) = widget;
    final owner = session.owner;
    if (owner == _owner) return;
    if (_owner != null) _wanted = null;
    _owner = store.owner = owner;
    _messenger.currentState?.clearSnackBars();
    _clearRemoved();
    if (session.expired) {
      if (_messenger.currentState case final messenger?) {
        messenger.showSnackBar(SnackBar(content: Text(messenger.context.texts.logInAgain)));
      }
    }
    // There is none before the first frame of a new user.
    final navigator = _navigator.currentState;
    if (session.expired && navigator != null) {
      _login = MaterialPageRoute(settings: _top, builder: (_) => const _LoginAbove());
      unawaited(navigator.push(_login!));
    } else if (owner != null && owner == _pagesOf) {
      navigator!
        ..popUntil((route) => route == _login)
        ..pop();
      _events.changed();
      if (_wanted case final address?) _go(address);
    } else {
      setState(() {
        _pagesOf = owner;
        _navigator = GlobalKey();
        _home = GlobalKey();
      });
    }
  }

  /// Clears what the phone keeps for an account that is deleted, and says that it is.
  void _clearRemoved() {
    final owner = widget.session.removed;
    if (owner == null) return;
    _outbox.forget(owner);
    _settings.photoFor = null;
    // The app may just be opening.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final messenger = _messenger.currentState;
      messenger?.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(messenger.context.texts.accountDeleted),
        ),
      );
    });
  }

  static const _top = RouteSettings(name: HomeScreen.address);

  /// What a new navigator starts with. By itself, it would go to the address that the browser opened
  /// at first, whoever is logged in by now.
  List<Route<void>> _firstPages(String _) {
    final address = _wanted ?? HomeScreen.address;
    final page = pageAt(address);
    if (_pagesOf == null) {
      final isPublic = publicPages.containsKey(address);
      // It is there now, and not once more after the login.
      if (isPublic) _wanted = null;
      return [
        MaterialPageRoute(
          // As it is, so that it is still there after a reload.
          settings: isPublic ? _top : RouteSettings(name: address),
          builder: (_) => const LoginScreen(),
        ),
        if (isPublic) page!,
      ];
    }
    final home = HomeScreen(key: _home, tab: HomeScreen.tabAt(address) ?? 0);
    return [MaterialPageRoute(settings: _top, builder: (_) => home), ?page];
  }

  /// Somebody has put another address into the browser while the app is open there.
  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    final address = knownAddress('${routeInformation.uri}');
    if (_owner == null && !publicPages.containsKey(address)) {
      _wanted = address;
      unawaited(SystemNavigator.routeInformationUpdated(uri: Uri.parse(address)));
    } else {
      _go(address);
    }
    return true;
  }

  /// Opens a page above the others. A tab is below all of them, so they close, as if the user went
  /// back: a form that is not sent yet asks first, and stays open.
  void _go(String address) {
    final navigator = _navigator.currentState;
    if (navigator == null) return;
    late Route<void> top;
    void look() => navigator.popUntil((route) {
      top = route;
      return true;
    });
    look();
    if (pageAt(address) case final page?) {
      if (top.settings.name != address) unawaited(navigator.push(page));
      return;
    }
    while (!top.isFirst) {
      if (top.popDisposition == RoutePopDisposition.doNotPop) {
        unawaited(navigator.maybePop());
        return;
      }
      navigator.pop();
      look();
    }
    _home.currentState?.open(HomeScreen.tabAt(address)!);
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
      onGenerateInitialRoutes: _firstPages,
      onGenerateRoute: (settings) => pageAt(settings.name),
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
