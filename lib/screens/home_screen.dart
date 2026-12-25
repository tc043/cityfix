import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notices.dart';
import '../data/report_events.dart';
import '../texts/texts.dart';
import 'map_tab.dart';
import 'overview_tab.dart';
import 'profile_tab.dart';
import 'report_form_screen.dart';
import 'reports_tab.dart';

/// The four tabs. One that was open keeps its place.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  /// What is older than this loads again when the user comes back to it.
  @visibleForTesting
  static Duration oldAfter = const Duration(minutes: 1);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static final _tabs = <({String Function(AppTexts) name, IconData icon, Widget page})>[
    (name: (texts) => texts.home, icon: Icons.home, page: const OverviewTab()),
    (name: (texts) => texts.reports, icon: Icons.report, page: const ReportsTab()),
    (name: (texts) => texts.map, icon: Icons.map, page: const MapTab()),
    (name: (texts) => texts.profile, icon: Icons.person, page: const ProfileTab()),
  ];

  int _tab = 0;
  final _opened = {0};
  DateTime _loaded = DateTime.now();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: _loadIfOld);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Others report as well, and a phone may keep the app open for days. The tabs keep their place.
  void _loadIfOld() {
    final now = DateTime.now();
    if (now.difference(_loaded) < HomeScreen.oldAfter) return;
    _loaded = now;
    context.read<ReportEvents>().changed();
  }

  void _open(int tab) {
    // One that opens for the first time loads by itself.
    if (tab != _tab && _opened.contains(tab)) _loadIfOld();
    setState(() {
      _tab = tab;
      _opened.add(tab);
    });
  }

  void _report() =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const ReportFormScreen()));

  @override
  Widget build(BuildContext context) {
    final Size(:width, :height) = MediaQuery.sizeOf(context);
    final wide = width >= 600;
    final hasRoom = height >= 480 && width > MediaQuery.textScalerOf(context).scale(160);
    final unread = context.select((Notices notices) => notices.unread + notices.flagged);
    Widget icon(int tab) => Badge.count(
      count: unread,
      isLabelVisible: unread > 0 && _tabs[tab].page is ProfileTab,
      child: Icon(_tabs[tab].icon),
    );
    return PopScope(
      // Back goes to the first tab, and only from there out of the app.
      canPop: _tab == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _open(0);
      },
      child: Scaffold(
        body: Row(
          children: [
            if (wide)
              // Or the keyboard goes back and forth between it and the buttons at the top.
              FocusTraversalGroup(
                child: NavigationRail(
                  scrollable: true,
                  labelType: NavigationRailLabelType.all,
                  selectedIndex: _tab,
                  onDestinationSelected: _open,
                  destinations: [
                    for (final (index, tab) in _tabs.indexed)
                      NavigationRailDestination(
                        icon: icon(index),
                        label: Text(tab.name(context.texts)),
                      ),
                  ],
                ),
              ),
            Expanded(
              // Not the context of the whole page: the Scaffold has taken off the keyboard and the
              // bar already, and the tabs would take them off once more.
              child: Builder(
                builder: (context) => MediaQuery.removePadding(
                  context: context,
                  removeLeft: wide,
                  child: SafeArea(
                    top: false,
                    bottom: false,
                    child: IndexedStack(
                      index: _tab,
                      children: [
                        for (final (index, tab) in _tabs.indexed)
                          _opened.contains(index) ? tab.page : const SizedBox.shrink(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        // Here and not in the tabs, so that a message pushes it up instead of covering it.
        floatingActionButton: _tab <= 1
            ? FloatingActionButton.extended(
                heroTag: null,
                isExtended: hasRoom,
                // Or a screen reader says the same twice.
                tooltip: hasRoom ? null : context.texts.reportProblem,
                onPressed: _report,
                icon: const Icon(Icons.add),
                label: Text(context.texts.reportProblem),
              )
            : null,
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: _open,
                destinations: [
                  for (final (index, tab) in _tabs.indexed)
                    NavigationDestination(icon: icon(index), label: tab.name(context.texts)),
                ],
              ),
      ),
    );
  }
}
