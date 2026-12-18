import 'package:material_ui/material_ui.dart';

import '../../core/models/moeflow_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../shared/widgets/moeflow_chrome.dart';
import '../project/project_detail_screen.dart';
import 'my_projects_tab.dart';

class TeamsTab extends StatefulWidget {
  const TeamsTab({super.key});

  @override
  State<TeamsTab> createState() => _TeamsTabState();
}

class _TeamsTabState extends State<TeamsTab> {
  bool _loadingTeams = true;
  bool _loadingDetails = false;
  int _projectsEpoch = 0;
  String? _error;

  List<MoeflowTeam> _teams = const [];
  MoeflowTeam? _selectedTeam;
  List<MoeflowProjectSet> _projectSets = const [];
  String? _selectedSetId; // null = all sets
  List<MoeflowProject> _projects = const [];
  String? _selectedProjectId;
  bool _includeFinished = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadTeams());
  }

  Future<void> _loadTeams() async {
    if (!mounted) return;
    setState(() {
      _loadingTeams = true;
      _error = null;
    });
    try {
      final ctrl = MoeflowScope.read(context);
      final res = await ctrl.api.getMyTeams(limit: 50);
      if (!mounted) return;
      final nextSelected = _selectedTeam != null
          ? res.items.where((t) => t.id == _selectedTeam!.id).firstOrNull ?? res.items.firstOrNull
          : res.items.firstOrNull;
      setState(() {
        _teams = res.items;
        _selectedTeam = nextSelected;
      });
      if (nextSelected != null) {
        await _loadTeamSetsAndProjects(nextSelected, resetSet: false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loadingTeams = false);
    }
  }

  Future<void> _loadTeamSetsAndProjects(MoeflowTeam team, {bool resetSet = true}) async {
    if (!mounted) return;
    final epoch = ++_projectsEpoch;
    setState(() {
      _loadingDetails = true;
      if (resetSet) {
        _selectedSetId = null;
        _selectedProjectId = null;
      }
    });
    try {
      final ctrl = MoeflowScope.read(context);
      final setsFut = ctrl.api.getTeamProjectSets(teamId: team.id, limit: 80);
      final projsFut = ctrl.api.getTeamProjects(
        teamId: team.id,
        projectSetId: resetSet ? null : _selectedSetId,
        statuses: _includeFinished ? const [0, 1] : const [0],
        limit: 50,
      );
      final results = await Future.wait([setsFut, projsFut]);
      if (!mounted || epoch != _projectsEpoch) return;
      final sets = (results[0] as PaginatedList<MoeflowProjectSet>).items;
      final projects = (results[1] as PaginatedList<MoeflowProject>).items;
      final nextProjId = (_selectedProjectId != null &&
              projects.any((p) => p.id == _selectedProjectId))
          ? _selectedProjectId
          : projects.firstOrNull?.id;
      setState(() {
        _projectSets = sets;
        _projects = projects;
        _selectedProjectId = nextProjId;
      });
    } catch (e) {
      if (!mounted || epoch != _projectsEpoch) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted && epoch == _projectsEpoch) setState(() => _loadingDetails = false);
    }
  }

  Future<void> _reloadProjectsOnly({bool showSpinner = true, String? preferProjectId}) async {
    final team = _selectedTeam;
    if (team == null) return;
    final epoch = ++_projectsEpoch;
    if (showSpinner || _projects.isEmpty) {
      setState(() => _loadingDetails = true);
    }
    try {
      final ctrl = MoeflowScope.read(context);
      final projs = await ctrl.api.getTeamProjects(
        teamId: team.id,
        projectSetId: _selectedSetId,
        statuses: _includeFinished ? const [0, 1] : const [0],
        limit: 50,
      );
      if (!mounted || epoch != _projectsEpoch) return;
      final items = projs.items;
      final preferred = preferProjectId ?? _selectedProjectId;
      final nextProjId = (preferred != null && items.any((p) => p.id == preferred))
          ? preferred
          : items.firstOrNull?.id;
      setState(() {
        _projects = items;
        _selectedProjectId = nextProjId;
      });
    } catch (e) {
      if (!mounted || epoch != _projectsEpoch) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted && epoch == _projectsEpoch) setState(() => _loadingDetails = false);
    }
  }

  Future<void> _showCreateTeamDialog() async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    var roles = ctrl.teamRoles;
    if (roles.isEmpty) {
      roles = await ctrl.api.getSystemRoles('team');
    }
    if (!mounted) return;
    final defaultRole = roles.where((r) => r.systemCode == 'member').firstOrNull ?? roles.firstOrNull;
    if (defaultRole == null) return;

    final nameCtrl = TextEditingController();
    final introCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        var saving = false;
        String? err;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              title: Text(isZh ? '创建新团队' : 'Create Team'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (err != null) ...[
                    Text(err!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(labelText: isZh ? '团队名称' : 'Team Name'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: introCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(labelText: isZh ? '团队简介（可选）' : 'Intro (optional)'),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                  child: Text(isZh ? '取消' : 'Cancel'),
                ),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          setModalState(() {
                            saving = true;
                            err = null;
                          });
                          try {
                            final created = await ctrl.api.createTeam(
                              name: nameCtrl.text,
                              intro: introCtrl.text,
                              defaultRoleId: defaultRole.id,
                            );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            setState(() => _selectedTeam = created);
                            await _loadTeams();
                          } catch (e) {
                            setModalState(() {
                              saving = false;
                              err = e.toString();
                            });
                          }
                        },
                  child: Text(isZh ? '创建' : 'Create'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showCreateProjectSetDialog(MoeflowTeam team) async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    final nameCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        var saving = false;
        String? err;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              title: Text(isZh ? '新建项目集' : 'New Project Set'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (err != null) ...[
                    Text(err!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: isZh ? '项目集名称（1–40字）' : 'Project Set Name (1–40 chars)',
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                  child: Text(isZh ? '取消' : 'Cancel'),
                ),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          setModalState(() {
                            saving = true;
                            err = null;
                          });
                          try {
                            final created = await ctrl.api.createProjectSet(
                              teamId: team.id,
                              name: nameCtrl.text,
                            );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            setState(() => _selectedSetId = created.id);
                            await _loadTeamSetsAndProjects(team, resetSet: false);
                          } catch (e) {
                            setModalState(() {
                              saving = false;
                              err = e.toString();
                            });
                          }
                        },
                  child: Text(isZh ? '创建' : 'Create'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showTeamMembersSheet(MoeflowTeam team) async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return FutureBuilder<PaginatedList<MoeflowUser>>(
          future: ctrl.api.getGroupMembers(groupTypePlural: 'teams', groupId: team.id, limit: 80),
          builder: (ctx, snap) {
            final tokens = MoeflowThemeTokens.of(ctx);
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.6,
              maxChildSize: 0.9,
              builder: (ctx, scrollCtrl) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isZh ? '${team.name} · 团队成员' : '${team.name} · Members',
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: snap.connectionState == ConnectionState.waiting
                            ? const Center(child: CircularProgressIndicator())
                            : snap.hasError
                                ? Center(child: Text(snap.error.toString()))
                                : ListView.separated(
                                    controller: scrollCtrl,
                                    itemCount: snap.data?.items.length ?? 0,
                                    separatorBuilder: (_, _) => Divider(height: 1, color: tokens.border),
                                    itemBuilder: (ctx, i) {
                                      final m = snap.data!.items[i];
                                      return ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        leading: CircleAvatar(
                                          backgroundColor: tokens.componentSelected,
                                          child: Text(
                                            (m.name.isNotEmpty ? m.name.characters.first : '?')
                                                .toUpperCase(),
                                            style: TextStyle(color: tokens.primaryAccent),
                                          ),
                                        ),
                                        title: Text(m.name),
                                        subtitle: m.signature.isNotEmpty ? Text(m.signature) : null,
                                        trailing: m.role != null
                                            ? Chip(
                                                label: Text(
                                                  m.role!.name,
                                                  style: const TextStyle(fontSize: 12),
                                                ),
                                              )
                                            : null,
                                      );
                                    },
                                  ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _showCreateProjectSheet(
    MoeflowTeam team, {
    bool openInNewScreen = true,
  }) async {
    final ctrl = MoeflowScope.read(context);
    var langs = ctrl.languages;
    if (langs.isEmpty) {
      langs = await ctrl.api.getLanguages();
    }
    var projRoles = ctrl.projectRoles;
    if (projRoles.isEmpty) {
      projRoles = await ctrl.api.getSystemRoles('project');
    }
    if (!mounted) return;

    final created = await showModalBottomSheet<MoeflowProject>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _CreateFourModeProjectSheet(
        team: team,
        projectSets: _projectSets,
        initialSetId: _selectedSetId,
        languages: langs,
        projectRoles: projRoles,
      ),
    );

    if (created != null && mounted) {
      await _reloadProjectsOnly(preferProjectId: created.id);
      if (!mounted) return;
      if (openInNewScreen) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ProjectDetailScreen(
              projectId: created.id,
              initialProject: created,
            ),
          ),
        );
        _reloadProjectsOnly();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;
    final isAdmin = ctrl.currentUser?.admin == true;
    final team = _selectedTeam;

    final screenSize = MediaQuery.sizeOf(context);
    final isWideLandscape = screenSize.width >= 760 && screenSize.width > screenSize.height;

    return Scaffold(
      appBar: isWideLandscape
          ? null
          : AppBar(
              title: Text(isZh ? '团队与项目集' : 'Teams & Project Sets'),
              actions: [
                if (team != null)
                  IconButton(
                    onPressed: () => _showTeamMembersSheet(team),
                    tooltip: isZh ? '团队成员' : 'Team members',
                    icon: const Icon(Icons.group_outlined),
                  ),
                IconButton(
                  onPressed: _showCreateTeamDialog,
                  tooltip: isZh ? '创建团队' : 'Create team',
                  icon: const Icon(Icons.group_add_outlined),
                ),
              ],
            ),
      floatingActionButton: !isWideLandscape &&
              team != null &&
              team.can(MoeflowPermissions.createProject, isSiteAdmin: isAdmin)
          ? FloatingActionButton.extended(
              onPressed: () => _showCreateProjectSheet(team),
              icon: const Icon(Icons.add_rounded),
              label: Text(isZh ? '新建项目' : 'New Project'),
            )
          : null,
      body: _loadingTeams
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? MoeflowEmptyOrErrorView(
                  icon: Icons.error_outline_rounded,
                  title: isZh ? '加载团队失败' : 'Failed to load teams',
                  message: _error,
                  actionLabel: isZh ? '重试' : 'Retry',
                  onAction: _loadTeams,
                  isError: true,
                )
              : _teams.isEmpty
                  ? MoeflowEmptyOrErrorView(
                      icon: Icons.groups_2_outlined,
                      title: isZh ? '尚未加入任何团队' : 'No Teams Joined Yet',
                      actionLabel: isZh ? '创建团队' : 'Create Team',
                      onAction: _showCreateTeamDialog,
                    )
                  : isWideLandscape
                      ? _buildDesktopMasterDetailBody(ctrl, tokens, isZh, isAdmin, team)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Team Selector Header + Status Filter (Portrait Mobile)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      initialValue: team?.id,
                                      isExpanded: true,
                                      decoration: InputDecoration(
                                        labelText: isZh ? '当前团队' : 'Active Team',
                                        isDense: true,
                                      ),
                                      items: [
                                        for (final t in _teams)
                                          DropdownMenuItem<String>(
                                            value: t.id,
                                            child: Text('${t.name} (${t.userCount})'),
                                          ),
                                      ],
                                      onChanged: (nextId) {
                                        final found =
                                            _teams.where((t) => t.id == nextId).firstOrNull;
                                        if (found != null) {
                                          setState(() {
                                            _selectedTeam = found;
                                            _selectedProjectId = null;
                                          });
                                          _loadTeamSetsAndProjects(found);
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilterChip(
                                    label: Text(isZh ? '含归档/完结' : 'All'),
                                    selected: _includeFinished,
                                    onSelected: (val) {
                                      setState(() => _includeFinished = val);
                                      _reloadProjectsOnly();
                                    },
                                  ),
                                ],
                              ),
                            ),

                            // Project Sets Horizontal Chip Bar
                            if (team != null)
                              SizedBox(
                                height: 46,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.symmetric(horizontal: 16),
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: ChoiceChip(
                                        label: Text(isZh ? '全部项目集' : 'All Sets'),
                                        selected: _selectedSetId == null,
                                        onSelected: (_) {
                                          setState(() => _selectedSetId = null);
                                          _reloadProjectsOnly();
                                        },
                                      ),
                                    ),
                                    for (final pset in _projectSets)
                                      Padding(
                                        padding: const EdgeInsets.only(right: 8),
                                        child: ChoiceChip(
                                          label: Text(pset.displayName(isZh)),
                                          selected: _selectedSetId == pset.id,
                                          onSelected: (_) {
                                            setState(() => _selectedSetId = pset.id);
                                            _reloadProjectsOnly();
                                          },
                                        ),
                                      ),
                                    if (team.can(
                                      MoeflowPermissions.createProjectSet,
                                      isSiteAdmin: isAdmin,
                                    ))
                                      ActionChip(
                                        avatar: Icon(
                                          Icons.create_new_folder_outlined,
                                          size: 16,
                                          color: tokens.primaryAccent,
                                        ),
                                        label: Text(isZh ? '新建集' : 'New Set'),
                                        onPressed: () => _showCreateProjectSetDialog(team),
                                      ),
                                  ],
                                ),
                              ),

                            const SizedBox(height: 6),
                            Expanded(
                              child: _loadingDetails
                                  ? const Center(child: CircularProgressIndicator())
                                  : _projects.isEmpty
                                      ? MoeflowEmptyOrErrorView(
                                          icon: Icons.folder_open_rounded,
                                          title: isZh ? '该项目集下暂无项目' : 'No projects in this set',
                                          actionLabel: team != null &&
                                                  team.can(
                                                    MoeflowPermissions.createProject,
                                                    isSiteAdmin: isAdmin,
                                                  )
                                              ? (isZh ? '新建四模式项目' : 'Create Project')
                                              : null,
                                          onAction: team != null
                                              ? () => _showCreateProjectSheet(team)
                                              : null,
                                        )
                                      : RefreshIndicator(
                                          onRefresh: _reloadProjectsOnly,
                                          child: ListView.separated(
                                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 88),
                                            itemCount: _projects.length,
                                            separatorBuilder: (_, _) => const SizedBox(height: 12),
                                            itemBuilder: (context, idx) {
                                              final proj = _projects[idx];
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
                                                  _reloadProjectsOnly();
                                                },
                                              );
                                            },
                                          ),
                                        ),
                            ),
                          ],
                        ),
    );
  }

  /// Desktop / Landscape Unified 3-Column Workspace (Teams/Sets | Projects | Images)
  /// mirroring original MoeFlow web `Team.tsx` -> `ProjectSet.tsx` -> `ProjectFiles.tsx`.
  Widget _buildDesktopMasterDetailBody(
    MoeflowAppController ctrl,
    MoeflowThemeTokens tokens,
    bool isZh,
    bool isAdmin,
    MoeflowTeam? team,
  ) {
    final activeSet = _selectedSetId == null
        ? null
        : _projectSets.where((s) => s.id == _selectedSetId).firstOrNull;
    final selectedProject =
        _projects.where((p) => p.id == _selectedProjectId).firstOrNull ??
            _projects.firstOrNull;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isRoomy = constraints.maxWidth >= 980;
        final setsWidth = isRoomy ? 208.0 : 168.0;
        final projectsWidth = isRoomy ? 280.0 : 220.0;

        return Row(
          children: [
            // Column 1: Active Team + Vertical Project Sets Navigation
            Container(
              width: setsWidth,
              color: tokens.surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 6, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            isZh ? '团队工作区' : 'Workspace',
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (team != null)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _showTeamMembersSheet(team),
                            tooltip: isZh ? '团队成员' : 'Team members',
                            icon: const Icon(Icons.group_outlined, size: 18),
                          ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _showCreateTeamDialog,
                          tooltip: isZh ? '创建团队' : 'Create team',
                          icon: const Icon(Icons.group_add_outlined, size: 18),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                    child: DropdownButtonFormField<String>(
                      initialValue: team?.id,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: isZh ? '当前团队' : 'Team',
                        isDense: true,
                      ),
                      items: [
                        for (final t in _teams)
                          DropdownMenuItem<String>(
                            value: t.id,
                            child: Text(
                              '${t.name} (${t.userCount})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (nextId) {
                        final found = _teams.where((t) => t.id == nextId).firstOrNull;
                        if (found != null) {
                          setState(() {
                            _selectedTeam = found;
                            _selectedProjectId = null;
                          });
                          _loadTeamSetsAndProjects(found);
                        }
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          isZh ? '项目集' : 'Sets',
                          style: TextStyle(
                            color: tokens.textMuted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (team != null &&
                            team.can(MoeflowPermissions.createProjectSet, isSiteAdmin: isAdmin))
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => _showCreateProjectSetDialog(team),
                            icon: const Icon(Icons.create_new_folder_outlined, size: 14),
                            label: Text(
                              isZh ? '新建' : 'New',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
                      children: [
                        _DesktopSetNavTile(
                          icon: Icons.layers_outlined,
                          label: isZh ? '全部项目集' : 'All Sets',
                          selected: _selectedSetId == null,
                          onTap: () {
                            setState(() {
                              _selectedSetId = null;
                              _selectedProjectId = null;
                            });
                            _reloadProjectsOnly();
                          },
                        ),
                        for (final pset in _projectSets)
                          _DesktopSetNavTile(
                            icon: pset.isDefault
                                ? Icons.inbox_outlined
                                : Icons.folder_outlined,
                            label: pset.displayName(isZh),
                            selected: _selectedSetId == pset.id,
                            onTap: () {
                              setState(() {
                                _selectedSetId = pset.id;
                                _selectedProjectId = null;
                              });
                              _reloadProjectsOnly();
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            VerticalDivider(width: 1, color: tokens.border),

            // Column 2: Selectable Projects List for the Active Team / Project Set
            Container(
              width: projectsWidth,
              color: tokens.surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: tokens.border)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.book_outlined, size: 16, color: tokens.primaryAccent),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                activeSet?.displayName(isZh) ??
                                    (isZh ? '全部项目 (${_projects.length})' : 'Projects (${_projects.length})'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: tokens.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (team != null &&
                                team.can(MoeflowPermissions.createProject, isSiteAdmin: isAdmin))
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: isZh ? '新建四模式项目' : 'Create Project',
                                onPressed: () =>
                                    _showCreateProjectSheet(team, openInNewScreen: false),
                                icon: Icon(
                                  Icons.add_circle_outline_rounded,
                                  size: 19,
                                  color: tokens.primaryAccent,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FilterChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              isZh ? '含归档 / 完结' : 'Include Archived',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            selected: _includeFinished,
                            onSelected: (val) {
                              setState(() => _includeFinished = val);
                              _reloadProjectsOnly();
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _loadingDetails
                        ? const Center(child: CircularProgressIndicator())
                        : _projects.isEmpty
                            ? MoeflowEmptyOrErrorView(
                                icon: Icons.folder_open_rounded,
                                title: isZh ? '暂无项目' : 'No projects',
                                actionLabel: team != null &&
                                        team.can(
                                          MoeflowPermissions.createProject,
                                          isSiteAdmin: isAdmin,
                                        )
                                    ? (isZh ? '新建项目' : 'Create Project')
                                    : null,
                                onAction: team != null
                                    ? () => _showCreateProjectSheet(team, openInNewScreen: false)
                                    : null,
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(10),
                                itemCount: _projects.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 8),
                                itemBuilder: (context, idx) {
                                  final proj = _projects[idx];
                                  return ProjectSummaryCard(
                                    project: proj,
                                    localeCode: ctrl.localeCode,
                                    isSelected: proj.id == selectedProject?.id,
                                    compact: true,
                                    onTap: () => setState(() => _selectedProjectId = proj.id),
                                  );
                                },
                              ),
                  ),
                ],
              ),
            ),
            VerticalDivider(width: 1, color: tokens.border),

            // Column 3: Inline Images Grid & Project Toolbar (NO need to jump to a project route!)
            Expanded(
              child: selectedProject == null
                  ? MoeflowEmptyOrErrorView(
                      icon: Icons.photo_library_outlined,
                      title: isZh ? '选择一个项目查看图片页稿' : 'Select a project to view images',
                      message: isZh
                          ? '在左侧选择项目集与项目，即可直接在此浏览页稿与进入标号翻译。'
                          : 'Select a project set and project on the left to view its manga pages directly here.',
                    )
                  : ProjectFilesPane(
                      key: ValueKey('team_project_files_${selectedProject.id}'),
                      projectId: selectedProject.id,
                      initialProject: selectedProject,
                      embeddedInDesktopWorkspace: true,
                      onProjectMutated: () => _reloadProjectsOnly(showSpinner: false),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _DesktopSetNavTile extends StatelessWidget {
  const _DesktopSetNavTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? tokens.componentSelected : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: selected ? tokens.primaryAccent : tokens.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? tokens.textPrimary : tokens.textSecondary,
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Signature `moeflow-irohamod` 4-Mode Project Creator (`翻嵌` / `翻校嵌` / `翻嵌作` / `翻校嵌作`).
class _CreateFourModeProjectSheet extends StatefulWidget {
  const _CreateFourModeProjectSheet({
    required this.team,
    required this.projectSets,
    required this.initialSetId,
    required this.languages,
    required this.projectRoles,
  });

  final MoeflowTeam team;
  final List<MoeflowProjectSet> projectSets;
  final String? initialSetId;
  final List<MoeflowLanguage> languages;
  final List<MoeflowRole> projectRoles;

  @override
  State<_CreateFourModeProjectSheet> createState() => _CreateFourModeProjectSheetState();
}

class _CreateFourModeProjectSheetState extends State<_CreateFourModeProjectSheet> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _introCtrl = TextEditingController();
  final TextEditingController _labelPlusCtrl = TextEditingController();

  late String _projectSetId;
  late String _sourceLangCode;
  late String _targetLangCode;
  late String _defaultRoleId;

  bool _withProofread = true;
  bool _withAuthor = false;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final defaultSet = widget.projectSets.where((s) => s.isDefault).firstOrNull ??
        widget.projectSets.firstOrNull;
    _projectSetId = widget.initialSetId ?? defaultSet?.id ?? '';

    _sourceLangCode =
        widget.languages.where((l) => l.code == 'ja').firstOrNull?.code ??
            widget.languages.firstOrNull?.code ??
            'ja';
    _targetLangCode =
        widget.languages.where((l) => l.code == 'zh-CN' || l.code == 'zh-TW').firstOrNull?.code ??
            widget.languages.lastOrNull?.code ??
            'zh-CN';

    final supporter = widget.projectRoles.where((r) => r.systemCode == 'supporter').firstOrNull ??
        widget.projectRoles.firstOrNull;
    _defaultRoleId = supporter?.id ?? '';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _introCtrl.dispose();
    _labelPlusCtrl.dispose();
    super.dispose();
  }

  List<MoeflowRole> get _availableDefaultRoles {
    if (_withProofread) return widget.projectRoles;
    return widget.projectRoles.where((r) => r.systemCode != 'proofreader').toList();
  }

  Future<void> _submit() async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    if (_nameCtrl.text.trim().isEmpty) {
      setState(() => _error = isZh ? '请输入项目名称' : 'Project name is required');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final proj = await ctrl.api.createProject(
        teamId: widget.team.id,
        projectSetId: _projectSetId,
        name: _nameCtrl.text,
        intro: _introCtrl.text,
        sourceLanguageCode: _sourceLangCode,
        targetLanguageCodes: [_targetLangCode],
        withProofread: _withProofread,
        withAuthor: _withAuthor,
        defaultRoleId: _defaultRoleId,
        labelplusTxt: _labelPlusCtrl.text,
        includeIrohaFields: ctrl.isIrohaMod,
      );
      if (mounted) Navigator.of(context).pop(proj);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;
    final mode = ProjectWorkflowMode.fromFlags(
      withProofread: _withProofread,
      withAuthor: _withAuthor,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isZh ? '创建协作项目' : 'Create Project',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (ctrl.isIrohaMod)
                  ProjectModeBadge(
                    withProofread: _withProofread,
                    withAuthor: _withAuthor,
                    localeCode: ctrl.localeCode,
                  ),
              ],
            ),
            if (ctrl.isIrohaMod) ...[
              const SizedBox(height: 6),
              Text(
                mode.fullLabel(ctrl.localeCode),
                style: TextStyle(color: tokens.textSecondary, fontSize: 13),
              ),
            ],
            const SizedBox(height: 14),

            if (_error != null) ...[
              Text(_error!, style: TextStyle(color: tokens.errorColor, fontSize: 13)),
              const SizedBox(height: 10),
            ],

            // Dual Check Cards for 4-Mode Workflow Selection (irohamod only)
            if (ctrl.isIrohaMod) ...[
              Row(
                children: [
                  Expanded(
                    child: _ModeCheckCard(
                      title: isZh ? '启用校对' : 'Proofreading',
                      subtitle: isZh ? '包含校对工序与采纳' : 'Include PR stage',
                      checked: _withProofread,
                      onChanged: (v) {
                        setState(() {
                          _withProofread = v;
                          if (!_withProofread &&
                              !_availableDefaultRoles.any((r) => r.id == _defaultRoleId)) {
                            _defaultRoleId = _availableDefaultRoles.firstOrNull?.id ?? '';
                          }
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ModeCheckCard(
                      title: isZh ? '启用原作者' : 'Author Credit',
                      subtitle: isZh ? '支持原作者与署名标号' : 'Group 3 author label',
                      checked: _withAuthor,
                      onChanged: (v) => setState(() => _withAuthor = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],

            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: isZh ? '项目名称（1–40字）' : 'Project Name',
                prefixIcon: const Icon(Icons.menu_book_rounded),
              ),
            ),
            const SizedBox(height: 12),

            if (widget.projectSets.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                initialValue: _projectSetId.isNotEmpty ? _projectSetId : null,
                decoration: InputDecoration(
                  labelText: isZh ? '所属项目集' : 'Project Set',
                ),
                items: [
                  for (final s in widget.projectSets)
                    DropdownMenuItem(
                      value: s.id,
                      child: Text(s.displayName(isZh)),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _projectSetId = v);
                },
              ),
              const SizedBox(height: 12),
            ],

            if (widget.languages.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _sourceLangCode,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: isZh ? '原文语言' : 'Source Lang',
                      ),
                      items: [
                        for (final l in widget.languages)
                          DropdownMenuItem(value: l.code, child: Text(l.displayName(isZh))),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _sourceLangCode = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _targetLangCode,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: isZh ? '目标语言' : 'Target Lang',
                      ),
                      items: [
                        for (final l in widget.languages)
                          DropdownMenuItem(value: l.code, child: Text(l.displayName(isZh))),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _targetLangCode = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            if (_availableDefaultRoles.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                initialValue: _defaultRoleId.isNotEmpty ? _defaultRoleId : null,
                decoration: InputDecoration(
                  labelText: isZh ? '新成员默认角色' : 'Default Member Role',
                ),
                items: [
                  for (final r in _availableDefaultRoles)
                    DropdownMenuItem(value: r.id, child: Text(r.name)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _defaultRoleId = v);
                },
              ),
              const SizedBox(height: 12),
            ],

            TextField(
              controller: _introCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: isZh ? '项目简介（可选）' : 'Project Intro (optional)',
              ),
            ),
            const SizedBox(height: 18),

            MoeflowGradientButton(
              label: isZh ? '创建项目' : 'Create Project',
              icon: Icons.check_rounded,
              isLoading: _submitting,
              expanded: true,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeCheckCard extends StatelessWidget {
  const _ModeCheckCard({
    required this.title,
    required this.subtitle,
    required this.checked,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool checked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    return InkWell(
      onTap: () => onChanged(!checked),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: checked ? tokens.componentSelected : tokens.elevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: checked ? tokens.focusRing : tokens.border,
            width: checked ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              checked ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
              size: 20,
              color: checked ? tokens.primaryAccent : tokens.textMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: tokens.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
