import 'package:material_ui/material_ui.dart';

import '../../core/state/app_controller.dart';
import 'global_search_tab.dart';
import 'my_projects_tab.dart';
import 'notices_and_me_tab.dart';
import 'teams_tab.dart';

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({super.key});

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  int _selectedIndex = 0;
  bool _shownLoginNoticePopup = false;

  static const List<Widget> _tabs = [
    MyProjectsTab(),
    TeamsTab(),
    GlobalSearchTab(),
    NoticesAndMeTab(),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_shownLoginNoticePopup) {
      final ctrl = MoeflowScope.of(context);
      final unread = ctrl.notices.where((n) => !n.read).toList();
      if (unread.isNotEmpty) {
        _shownLoginNoticePopup = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final isZh = ctrl.isZh;
          final first = unread.first;
          showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(first.title),
              content: SingleChildScrollView(child: Text(first.content)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(isZh ? '稍后查看' : 'Later'),
                ),
                FilledButton(
                  onPressed: () {
                    ctrl.markNoticesRead([first.id]);
                    Navigator.of(ctx).pop();
                  },
                  child: Text(isZh ? '我知道了' : 'Got it'),
                ),
              ],
            ),
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final strings = ctrl.strings;
    final unreadCount = ctrl.unreadNoticeCount;

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _tabs,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard_rounded),
            label: strings.t('nav.projects'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.groups_2_outlined),
            selectedIcon: const Icon(Icons.groups_2_rounded),
            label: strings.t('nav.teams'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.manage_search_rounded),
            selectedIcon: const Icon(Icons.manage_search_rounded),
            label: strings.t('nav.search'),
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: unreadCount > 0,
              label: Text('$unreadCount'),
              child: const Icon(Icons.person_outline_rounded),
            ),
            selectedIcon: Badge(
              isLabelVisible: unreadCount > 0,
              label: Text('$unreadCount'),
              child: const Icon(Icons.person_rounded),
            ),
            label: strings.t('nav.me'),
          ),
        ],
      ),
    );
  }
}
