import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/notices.dart';
import 'map_tab.dart';
import 'overview_tab.dart';
import 'profile_tab.dart';
import 'reports_tab.dart';

/// The four tabs. One that was open keeps its place.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _tabs = <Widget>[OverviewTab(), ReportsTab(), MapTab(), ProfileTab()];

  int _tab = 0;
  final _opened = {0};

  void _open(int tab) => setState(() {
    _tab = tab;
    _opened.add(tab);
  });

  @override
  Widget build(BuildContext context) {
    final unread = context.select((Notices notices) => notices.unread);
    return PopScope(
      // Back goes to the first tab, and only from there out of the app.
      canPop: _tab == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _open(0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            for (final (index, tab) in _tabs.indexed)
              _opened.contains(index) ? tab : const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _open,
          destinations: [
            const NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
            const NavigationDestination(icon: Icon(Icons.report), label: 'Reports'),
            const NavigationDestination(icon: Icon(Icons.map), label: 'Map'),
            NavigationDestination(
              icon: Badge.count(
                count: unread,
                isLabelVisible: unread > 0,
                child: const Icon(Icons.person),
              ),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}
