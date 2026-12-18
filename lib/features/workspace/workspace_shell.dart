import 'package:material_ui/material_ui.dart';

import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../shared/widgets/theme_picker_sheet.dart';
import '../../shared/widgets/workspace_tab_visibility.dart';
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
  bool _desktopRailHidden = false;
  bool _desktopRailExpanded = false;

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
      children: [
        for (var i = 0; i < _tabs.length; i++)
          WorkspaceTabVisibility(
            isVisible: _selectedIndex == i,
            child: _tabs[i],
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktopOrTablet =
            constraints.maxWidth >= 760 && constraints.maxWidth > constraints.maxHeight;
        if (isDesktopOrTablet) {
          final isExtended = _desktopRailExpanded && constraints.maxWidth >= 960;
          return Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                Row(
                  children: [
                    if (!_desktopRailHidden) ...[
                      NavigationRail(
                        selectedIndex: _selectedIndex,
                        extended: isExtended,
                        labelType: isExtended
                            ? NavigationRailLabelType.none
                            : NavigationRailLabelType.all,
                        minWidth: 64,
                        minExtendedWidth: 176,
                        backgroundColor: tokens.surface,
                        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
                        leading: Padding(
                          padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    padding: const EdgeInsets.all(3.5),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(9),
                                      border: Border.all(color: tokens.border),
                                    ),
                                    child: Image.asset(
                                      'assets/icon/moeflow_logo.png',
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                  if (isExtended) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      strings.siteName,
                                      style: TextStyle(
                                        color: tokens.textPrimary,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              IconButton(
                                key: const Key('pc_rail_hide_btn'),
                                visualDensity: VisualDensity.compact,
                                tooltip: ctrl.isZh ? '隐藏侧边栏' : 'Hide Sidebar',
                                onPressed: () => setState(() => _desktopRailHidden = true),
                                icon: Icon(
                                  Icons.chevron_left_rounded,
                                  size: 18,
                                  color: tokens.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        trailing: Expanded(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (constraints.maxWidth >= 960)
                                    IconButton(
                                      key: const Key('pc_rail_expand_btn'),
                                      visualDensity: VisualDensity.compact,
                                      tooltip: isExtended
                                          ? (ctrl.isZh ? '收起标签' : 'Collapse Labels')
                                          : (ctrl.isZh ? '展开标签' : 'Expand Labels'),
                                      onPressed: () => setState(
                                        () => _desktopRailExpanded = !_desktopRailExpanded,
                                      ),
                                      icon: Icon(
                                        isExtended
                                            ? Icons.unfold_less_rounded
                                            : Icons.unfold_more_rounded,
                                        size: 18,
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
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
                                      size: 20,
                                      color: tokens.primaryAccent,
                                    ),
                                  ),
                                ],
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
                    ],
                    Expanded(child: bodyStack),
                  ],
                ),
                if (_desktopRailHidden)
                  Positioned(
                    left: 10,
                    bottom: 12,
                    child: Material(
                      elevation: 3,
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        key: const Key('pc_rail_show_btn'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _desktopRailHidden = false),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: tokens.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Badge(
                                isLabelVisible: unreadCount > 0,
                                label: Text('$unreadCount'),
                                child: Icon(
                                  Icons.menu_open_rounded,
                                  size: 18,
                                  color: tokens.primaryAccent,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 17,
                                color: tokens.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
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
