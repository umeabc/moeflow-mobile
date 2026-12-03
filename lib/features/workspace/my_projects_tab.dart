import 'package:material_ui/material_ui.dart';

import '../../core/models/moeflow_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../shared/widgets/moeflow_chrome.dart';
import '../project/project_detail_screen.dart';

class MyProjectsTab extends StatefulWidget {
  const MyProjectsTab({super.key});

  @override
  State<MyProjectsTab> createState() => _MyProjectsTabState();
}

class _MyProjectsTabState extends State<MyProjectsTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _showFinishedAndArchived = false;
  bool _loading = true;
  String? _error;
  List<MoeflowProject> _projects = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadProjects());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProjects() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ctrl = MoeflowScope.read(context);
      final res = await ctrl.api.getMyProjects(
        statuses: _showFinishedAndArchived ? const [1] : const [0],
        word: _searchCtrl.text,
        limit: 50,
      );
      if (!mounted) return;
      setState(() => _projects = res.items);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;

    return Scaffold(
      appBar: AppBar(
        title: Text(isZh ? '我的项目' : 'My Projects'),
        actions: [
          IconButton(
            onPressed: _loadProjects,
            tooltip: isZh ? '刷新' : 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWideLandscape =
              constraints.maxWidth >= 760 && constraints.maxWidth > constraints.maxHeight;

          final statusBar = Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: tokens.elevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tokens.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _StatusFilterPill(
                    label: ctrl.strings.t('project.working'),
                    selected: !_showFinishedAndArchived,
                    onTap: () {
                      if (_showFinishedAndArchived) {
                        setState(() => _showFinishedAndArchived = false);
                        _loadProjects();
                      }
                    },
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _StatusFilterPill(
                    label: ctrl.strings.t('project.finishedAndArchived'),
                    selected: _showFinishedAndArchived,
                    onTap: () {
                      if (!_showFinishedAndArchived) {
                        setState(() => _showFinishedAndArchived = true);
                        _loadProjects();
                      }
                    },
                  ),
                ),
              ],
            ),
          );

          final searchInput = TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: isZh ? '按项目名称过滤…' : 'Filter projects by name…',
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchCtrl.clear();
                        _loadProjects();
                      },
                      icon: const Icon(Icons.clear_rounded, size: 18),
                    )
                  : null,
            ),
            onSubmitted: (_) => _loadProjects(),
          );

          return Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  isWideLandscape ? 24 : 16,
                  isWideLandscape ? 12 : 8,
                  isWideLandscape ? 24 : 16,
                  12,
                ),
                child: isWideLandscape
                    ? Row(
                        children: [
                          SizedBox(width: 340, child: statusBar),
                          const Spacer(),
                          SizedBox(width: 300, child: searchInput),
                        ],
                      )
                    : Column(
                        children: [
                          statusBar,
                          const SizedBox(height: 10),
                          searchInput,
                        ],
                      ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? MoeflowEmptyOrErrorView(
                            icon: Icons.cloud_off_rounded,
                            title: isZh ? '加载项目失败' : 'Failed to load projects',
                            message: _error,
                            actionLabel: isZh ? '重试' : 'Retry',
                            onAction: _loadProjects,
                            isError: true,
                          )
                        : _projects.isEmpty
                            ? MoeflowEmptyOrErrorView(
                                icon: Icons.auto_stories_outlined,
                                title: isZh ? '暂无相关项目' : 'No projects here yet',
                                message: isZh
                                    ? '前往「团队」标签页浏览团队项目集或创建新项目。'
                                    : 'Open the Teams tab to browse project sets or create a new project.',
                              )
                            : RefreshIndicator(
                                onRefresh: _loadProjects,
                                child: isWideLandscape
                                    ? GridView.builder(
                                        padding: const EdgeInsets.fromLTRB(24, 4, 24, 28),
                                        gridDelegate:
                                            const SliverGridDelegateWithMaxCrossAxisExtent(
                                          maxCrossAxisExtent: 420,
                                          mainAxisExtent: 192,
                                          crossAxisSpacing: 14,
                                          mainAxisSpacing: 14,
                                        ),
                                        itemCount: _projects.length,
                                        itemBuilder: (context, index) {
                                          final proj = _projects[index];
                                          return ProjectSummaryCard(
                                            project: proj,
                                            localeCode: ctrl.localeCode,
                                            onTap: () async {
                                              await Navigator.of(context).push(
                                                MaterialPageRoute<void>(
                                                  builder: (_) => ProjectDetailScreen(
                                                    projectId: proj.id,
                                                    initialProject: proj,
                                                  ),
                                                ),
                                              );
                                              _loadProjects();
                                            },
                                          );
                                        },
                                      )
                                    : ListView.separated(
                                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                                        itemCount: _projects.length,
                                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                                        itemBuilder: (context, index) {
                                          final proj = _projects[index];
                                          return ProjectSummaryCard(
                                            project: proj,
                                            localeCode: ctrl.localeCode,
                                            onTap: () async {
                                              await Navigator.of(context).push(
                                                MaterialPageRoute<void>(
                                                  builder: (_) => ProjectDetailScreen(
                                                    projectId: proj.id,
                                                    initialProject: proj,
                                                  ),
                                                ),
                                              );
                                              _loadProjects();
                                            },
                                          );
                                        },
                                      ),
                              ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class ProjectSummaryCard extends StatelessWidget {
  const ProjectSummaryCard({
    super.key,
    required this.project,
    required this.localeCode,
    required this.onTap,
  });

  final MoeflowProject project;
  final String localeCode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = localeCode.toLowerCase().startsWith('zh');
    final teamName = project.team?.name ?? '';
    final setName = project.projectSet?.displayName(isZh) ?? '';

    return MoeflowPrismCard(
      onTap: onTap,
      isTypesetCompleted:
          project.imageFileCount > 0 && project.typesetFileCount >= project.imageFileCount,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (teamName.isNotEmpty || setName.isNotEmpty) ...[
            Text(
              [if (teamName.isNotEmpty) teamName, if (setName.isNotEmpty) setName].join(' › '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tokens.textMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  project.name,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ProjectModeBadge(
                withProofread: project.withProofread,
                withAuthor: project.withAuthor,
                localeCode: localeCode,
                compact: true,
              ),
              if (project.isArchived || project.isFinished) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: tokens.componentMuted,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: tokens.border),
                  ),
                  child: Text(
                    project.isArchived
                        ? (isZh ? '已归档' : 'Archived')
                        : (isZh ? '已完结' : 'Finished'),
                    style: TextStyle(
                      color: tokens.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (project.intro.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              project.intro,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: tokens.textSecondary, fontSize: 13),
            ),
          ],
          const SizedBox(height: 12),
          // 3-Stage Progress Summary (Translate / Proofread / Typeset)
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              _MiniStatProgress(
                label: isZh ? '译' : 'TL',
                current: project.translatedSourceCount,
                total: project.sourceCount,
                color: tokens.primaryAccent,
              ),
              if (project.withProofread)
                _MiniStatProgress(
                  label: isZh ? '校' : 'PR',
                  current: project.checkedSourceCount,
                  total: project.sourceCount,
                  color: tokens.focusRing,
                ),
              _MiniStatProgress(
                label: isZh ? '嵌' : 'TS',
                current: project.typesetFileCount,
                total: project.imageFileCount,
                color: tokens.successColor,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStatProgress extends StatelessWidget {
  const _MiniStatProgress({
    required this.label,
    required this.current,
    required this.total,
    required this.color,
  });

  final String label;
  final int current;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    final ratio = total <= 0 ? 0.0 : (current / total).clamp(0.0, 1.0);
    return SizedBox(
      width: 96,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '$current/$total',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 5,
              backgroundColor: tokens.componentMuted,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusFilterPill extends StatelessWidget {
  const _StatusFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    return Material(
      color: selected
          ? (tokens.brightness == Brightness.dark ? tokens.componentSelected : Colors.white)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          height: 38,
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected ? tokens.textPrimary : tokens.textSecondary,
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
