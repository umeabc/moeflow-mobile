import 'package:material_ui/material_ui.dart';

import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../shared/widgets/theme_picker_sheet.dart';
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
  final GlobalKey _tabsKey = GlobalKey();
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
    final tokens = MoeflowThemeTokens.of(context);
    final strings = ctrl.strings;
    final unreadCount = ctrl.unreadNoticeCount;

    final bodyStack = IndexedStack(
      key: _tabsKey,
      index: _selectedIndex,
      children: _tabs,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktopOrTablet =
            constraints.maxWidth >= 760 && constraints.maxWidth > constraints.maxHeight;
        if (isDesktopOrTablet) {
          final isExtended = constraints.maxWidth >= 1060;
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: _selectedIndex,
                  extended: isExtended,
                  backgroundColor: tokens.surface,
                  onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
                  leading: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 16),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: tokens.border),
                          ),
                          child: Image.asset(
                            'assets/icon/moeflow_logo.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                        if (isExtended) ...[
                          const SizedBox(width: 10),
                          Text(
                            strings.siteName,
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  trailing: Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: IconButton(
                          tooltip: ctrl.isZh ? '主题配色与语言' : 'Theme & Language',
                          onPressed: () => ThemePickerSheet.show(
                            context,
                            currentPalette: ctrl.palette,
                            currentThemeMode: ctrl.themeMode,
                            currentLocaleCode: ctrl.localeCode,
                            onPaletteChanged: ctrl.setPalette,
                            onThemeModeChanged: ctrl.setThemeMode,
                            onLocaleChanged: ctrl.setLocaleCode,
                          ),
                          icon: Icon(
                            Icons.palette_outlined,
                            color: tokens.primaryAccent,
                          ),
                        ),
                      ),
                    ),
                  ),
                  destinations: [
                    NavigationRailDestination(
                      icon: const Icon(Icons.dashboard_outlined),
                      selectedIcon: const Icon(Icons.dashboard_rounded),
                      label: Text(strings.t('nav.projects')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.groups_2_outlined),
                      selectedIcon: const Icon(Icons.groups_2_rounded),
                      label: Text(strings.t('nav.teams')),
                    ),
                    NavigationRailDestination(
                      icon: const Icon(Icons.manage_search_rounded),
                      selectedIcon: const Icon(Icons.manage_search_rounded),
                      label: Text(strings.t('nav.search')),
                    ),
                    NavigationRailDestination(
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
                      label: Text(strings.t('nav.me')),
                    ),
                  ],
                ),
                VerticalDivider(width: 1, thickness: 1, color: tokens.border),
                Expanded(child: bodyStack),
              ],
            ),
          );
        }

        return Scaffold(
          body: bodyStack,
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
      },
    );
  }
}
