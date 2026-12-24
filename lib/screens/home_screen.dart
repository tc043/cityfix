import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notices.dart';
import '../data/report_events.dart';
import 'map_tab.dart';
import 'overview_tab.dart';
import 'profile_tab.dart';
import 'report_form_screen.dart';
import 'reports_tab.dart';

/// The four tabs. One that was open keeps its place.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  /// After this long out of sight, the app loads everything again.
  @visibleForTesting
  static Duration longAway = const Duration(minutes: 5);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _tabs = <({String name, IconData icon, Widget page})>[
    (name: 'Home', icon: Icons.home, page: OverviewTab()),
    (name: 'Reports', icon: Icons.report, page: ReportsTab()),
    (name: 'Map', icon: Icons.map, page: MapTab()),
    (name: 'Profile', icon: Icons.person, page: ProfileTab()),
  ];

  int _tab = 0;
  final _opened = {0};
  DateTime? _hidden;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: () => _hidden = DateTime.now(), onShow: _shown);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// A phone may keep the app open for days, and "the last 24 hours" are others by then.
  void _shown() {
    final hidden = _hidden;
    if (hidden == null || DateTime.now().difference(hidden) < HomeScreen.longAway) return;
    context.read<ReportEvents>().changed();
  }

  void _open(int tab) => setState(() {
    _tab = tab;
    _opened.add(tab);
  });

  void _report() =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const ReportFormScreen()));

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final unread = context.select((Notices notices) => notices.unread);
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
              NavigationRail(
                scrollable: true,
                labelType: NavigationRailLabelType.all,
                selectedIndex: _tab,
                onDestinationSelected: _open,
                destinations: [
                  for (final (index, tab) in _tabs.indexed)
                    NavigationRailDestination(icon: icon(index), label: Text(tab.name)),
                ],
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
                isExtended: MediaQuery.sizeOf(context).height >= 480,
                tooltip: 'Report a problem',
                onPressed: _report,
                icon: const Icon(Icons.add),
                label: const Text('Report a problem'),
              )
            : null,
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: _open,
                destinations: [
                  for (final (index, tab) in _tabs.indexed)
                    NavigationDestination(icon: icon(index), label: tab.name),
                ],
              ),
      ),
    );
  }
}
