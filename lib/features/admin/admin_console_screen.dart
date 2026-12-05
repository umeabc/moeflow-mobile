import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/moeflow_models.dart';
import '../../core/network/moeflow_image_cache.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../shared/widgets/moeflow_chrome.dart';

enum _AdminSection {
  overview,
  users,
  moderation,
  teams,
  contributions,
  inviteCodes,
  notices,
  siteSettings,
  logs,
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var idx = 0;
  while (value >= 1024 && idx < units.length - 1) {
    value /= 1024;
    idx++;
  }
  return '${value.toStringAsFixed(idx == 0 ? 0 : 1)} ${units[idx]}';
}

/// Integrated Site Administrator Console (`/v1/admin/*`).
/// Only reachable when `MoeflowUser.admin == true`.
class AdminConsoleScreen extends StatefulWidget {
  const AdminConsoleScreen({super.key});

  @override
  State<AdminConsoleScreen> createState() => _AdminConsoleScreenState();
}

class _AdminConsoleScreenState extends State<AdminConsoleScreen> {
  _AdminSection _section = _AdminSection.overview;

  String _sectionLabel(_AdminSection s, bool isZh) {
    return switch (s) {
      _AdminSection.overview => isZh ? '管理概览' : 'Overview',
      _AdminSection.users => isZh ? '用户管理' : 'Users',
      _AdminSection.moderation => isZh ? '图片审核' : 'Moderation',
      _AdminSection.teams => isZh ? '团队管理' : 'Teams',
      _AdminSection.contributions => isZh ? '贡献统计' : 'Contributions',
      _AdminSection.inviteCodes => isZh ? '邀请码' : 'Invite Codes',
      _AdminSection.notices => isZh ? '站点公告' : 'Notices',
      _AdminSection.siteSettings => isZh ? '站点设置' : 'Site Settings',
      _AdminSection.logs => isZh ? '系统日志' : 'Logs',
    };
  }

  IconData _sectionIcon(_AdminSection s) {
    return switch (s) {
      _AdminSection.overview => Icons.dashboard_customize_outlined,
      _AdminSection.users => Icons.manage_accounts_outlined,
      _AdminSection.moderation => Icons.verified_user_outlined,
      _AdminSection.teams => Icons.groups_outlined,
      _AdminSection.contributions => Icons.bar_chart_rounded,
      _AdminSection.inviteCodes => Icons.confirmation_number_outlined,
      _AdminSection.notices => Icons.campaign_outlined,
      _AdminSection.siteSettings => Icons.settings_applications_outlined,
      _AdminSection.logs => Icons.receipt_long_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;
    final isAdmin = ctrl.currentUser?.admin == true;

    if (!isAdmin) {
      return Scaffold(
        appBar: AppBar(title: Text(isZh ? '管理后台' : 'Admin Console')),
        body: MoeflowEmptyOrErrorView(
          icon: Icons.admin_panel_settings_outlined,
          title: isZh ? '仅站点管理员可访问' : 'Site Administrators Only',
          message: isZh
              ? '当前账号不是站点管理员，无法访问后台管理功能。'
              : 'Your account does not have site administrator privileges.',
        ),
      );
    }

    final screenSize = MediaQuery.sizeOf(context);
    final isWideLandscape = screenSize.width >= 760 && screenSize.width > screenSize.height;
    final availableSections = ctrl.isIrohaMod
        ? _AdminSection.values
        : const [
            _AdminSection.users,
            _AdminSection.moderation,
            _AdminSection.siteSettings,
          ];
    final activeSection =
        availableSections.contains(_section) ? _section : availableSections.first;

    final bodyPane = KeyedSubtree(
      key: ValueKey(activeSection),
      child: switch (activeSection) {
        _AdminSection.overview => _AdminOverviewPane(
            onNavigate: (next) => setState(() => _section = next),
          ),
        _AdminSection.users => const _AdminUsersPane(),
        _AdminSection.moderation => const _AdminModerationPane(),
        _AdminSection.teams => const _AdminTeamsPane(),
        _AdminSection.contributions => const _AdminContributionsPane(),
        _AdminSection.inviteCodes => const _AdminInviteCodesPane(),
        _AdminSection.notices => const _AdminNoticesPane(),
        _AdminSection.siteSettings => const _AdminSiteSettingsPane(),
        _AdminSection.logs => const _AdminLogsPane(),
      },
    );

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.admin_panel_settings_rounded, size: 20, color: tokens.primaryAccent),
            const SizedBox(width: 8),
            Text(
              isZh
                  ? '管理后台 · ${_sectionLabel(activeSection, isZh)}'
                  : 'Admin Console · ${_sectionLabel(activeSection, isZh)}',
            ),
          ],
        ),
      ),
      body: isWideLandscape
          ? Row(
              children: [
                SizedBox(
                  width: 214,
                  child: Material(
                    color: tokens.surface,
                    child: ListView(
                    padding: const EdgeInsets.all(10),
                    children: [
                      for (final sec in availableSections)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: ListTile(
                            dense: true,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            selected: activeSection == sec,
                            selectedTileColor: tokens.componentSelected,
                            leading: Icon(
                              _sectionIcon(sec),
                              size: 19,
                              color: activeSection == sec
                                  ? tokens.primaryAccent
                                  : tokens.textSecondary,
                            ),
                            title: Text(
                              _sectionLabel(sec, isZh),
                              style: TextStyle(
                                color: activeSection == sec
                                    ? tokens.textPrimary
                                    : tokens.textSecondary,
                                fontSize: 13.5,
                                fontWeight:
                                    activeSection == sec ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                            onTap: () => setState(() => _section = sec),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              VerticalDivider(width: 1, color: tokens.border),
                Expanded(child: bodyPane),
              ],
            )
          : Column(
              children: [
                SizedBox(
                  height: 48,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    itemCount: availableSections.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, idx) {
                      final sec = availableSections[idx];
                      return ChoiceChip(
                        label: Text(_sectionLabel(sec, isZh)),
                        selected: activeSection == sec,
                        onSelected: (_) => setState(() => _section = sec),
                      );
                    },
                  ),
                ),
                Divider(height: 1, color: tokens.border),
                Expanded(child: bodyPane),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// 1. Overview & Server Status
// ---------------------------------------------------------------------------

class _AdminOverviewPane extends StatefulWidget {
  const _AdminOverviewPane({required this.onNavigate});

  final ValueChanged<_AdminSection> onNavigate;

  @override
  State<_AdminOverviewPane> createState() => _AdminOverviewPaneState();
}

class _AdminOverviewPaneState extends State<_AdminOverviewPane> {
  bool _loading = true;
  List<AdminTeamSummary> _teams = const [];
  AdminStorageUsage? _storage;
  AdminSystemStatus? _system;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final ctrl = MoeflowScope.read(context);
    try {
      final teams = await ctrl.api.adminListTeams();
      AdminStorageUsage? storage;
      AdminSystemStatus? system;
      try {
        storage = await ctrl.api.adminGetStorageUsage();
      } catch (_) {}
      try {
        system = await ctrl.api.adminGetSystemStatus();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _teams = teams;
        _storage = storage;
        _system = system;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final totalProjects = _teams.fold<int>(0, (sum, t) => sum + t.projectCount);
    final totalImages = _teams.fold<int>(0, (sum, t) => sum + t.imageCount);
    final storageLabel = _storage == null
        ? '—'
        : '${_formatBytes(_storage!.free)} / ${_formatBytes(_storage!.total)}';

    String pct(double? v) => v == null ? '—' : '${v.toStringAsFixed(1)}%';

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isZh
                          ? '你好，${ctrl.currentUser?.name ?? 'Admin'}'
                          : 'Hello, ${ctrl.currentUser?.name ?? 'Admin'}',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      isZh ? '站点运行摘要与快捷管理入口' : 'Site summary & quick admin controls',
                      style: TextStyle(color: tokens.textMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: Text(isZh ? '刷新' : 'Refresh'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _StatMetricCard(
                title: isZh ? '团队总数' : 'Teams',
                value: '${_teams.length}',
                icon: Icons.groups_outlined,
                onTap: () => widget.onNavigate(_AdminSection.teams),
              ),
              _StatMetricCard(
                title: isZh ? '项目总数' : 'Projects',
                value: '$totalProjects',
                icon: Icons.menu_book_outlined,
                onTap: () => widget.onNavigate(_AdminSection.teams),
              ),
              _StatMetricCard(
                title: isZh ? '图片页稿' : 'Images',
                value: '$totalImages',
                icon: Icons.image_outlined,
                onTap: () => widget.onNavigate(_AdminSection.moderation),
              ),
              _StatMetricCard(
                title: isZh
                    ? '存储 (${_storage?.storageType.isNotEmpty == true ? _storage!.storageType : 'Disk'})'
                    : 'Storage',
                value: storageLabel,
                icon: Icons.cloud_queue_rounded,
                onTap: () => widget.onNavigate(_AdminSection.siteSettings),
              ),
            ],
          ),
          const SizedBox(height: 18),
          MoeflowPrismCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isZh ? '服务器系统状态' : 'Server System Status',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                _KvRow(label: 'CPU', value: pct(_system?.cpuPercent)),
                _KvRow(label: isZh ? '内存' : 'Memory', value: pct(_system?.memoryPercent)),
                _KvRow(label: isZh ? '磁盘' : 'Disk', value: pct(_system?.diskPercent)),
                _KvRow(
                  label: isZh ? '后端版本' : 'System Version',
                  value: _system?.systemVersion ?? '—',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatMetricCard extends StatelessWidget {
  const _StatMetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    return SizedBox(
      width: 210,
      child: MoeflowPrismCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: tokens.primaryAccent, size: 20),
            const SizedBox(height: 8),
            Text(title, style: TextStyle(color: tokens.textSecondary, fontSize: 12)),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KvRow extends StatelessWidget {
  const _KvRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(label, style: TextStyle(color: tokens.textSecondary, fontSize: 13)),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              color: tokens.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Users Management
// ---------------------------------------------------------------------------

class _AdminUsersPane extends StatefulWidget {
  const _AdminUsersPane();

  @override
  State<_AdminUsersPane> createState() => _AdminUsersPaneState();
}

class _AdminUsersPaneState extends State<_AdminUsersPane> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _loading = true;
  List<MoeflowUser> _users = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ctrl = MoeflowScope.read(context);
      final res = await ctrl.api.adminListUsers(word: _searchCtrl.text, limit: 50);
      if (!mounted) return;
      setState(() => _users = res.items);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showCreateUserDialog() async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    final emailCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final pwdCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        var saving = false;
        String? err;
        return StatefulBuilder(
          builder: (ctx, setModalState) => AlertDialog(
            title: Text(isZh ? '新建用户' : 'Create User'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (err != null) ...[
                  Text(err!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: emailCtrl,
                  decoration: InputDecoration(labelText: isZh ? '邮箱' : 'Email'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(labelText: isZh ? '用户名' : 'Username'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: pwdCtrl,
                  obscureText: true,
                  decoration: InputDecoration(labelText: isZh ? '初始密码' : 'Password'),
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
                          await ctrl.api.adminCreateUser(
                            email: emailCtrl.text,
                            name: nameCtrl.text,
                            password: pwdCtrl.text,
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          _load();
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
          ),
        );
      },
    );
  }

  Future<void> _showResetPasswordDialog(MoeflowUser u) async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    final pwdCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isZh ? '重置密码 · ${u.name}' : 'Reset Password · ${u.name}'),
        content: TextField(
          controller: pwdCtrl,
          obscureText: true,
          decoration: InputDecoration(labelText: isZh ? '新密码（至少6位）' : 'New Password'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isZh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await ctrl.api.adminEditUserPassword(userId: u.id, password: pwdCtrl.text);
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(isZh ? '密码已更新' : 'Password updated')),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                }
              }
            },
            child: Text(isZh ? '确定' : 'Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: isZh ? '按用户名或邮箱搜索用户…' : 'Search users…',
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                  onSubmitted: (_) => _load(),
                ),
              ),
              const SizedBox(width: 10),
              MoeflowGradientButton(
                label: isZh ? '新建用户' : 'New User',
                icon: Icons.person_add_outlined,
                compact: true,
                onPressed: _showCreateUserDialog,
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? MoeflowEmptyOrErrorView(
                      icon: Icons.error_outline_rounded,
                      title: isZh ? '加载用户失败' : 'Failed to load users',
                      message: _error,
                      actionLabel: isZh ? '重试' : 'Retry',
                      onAction: _load,
                      isError: true,
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                      itemCount: _users.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final u = _users[idx];
                        return MoeflowPrismCard(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            u.name,
                                            style: TextStyle(
                                              color: tokens.textPrimary,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        if (u.admin) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: tokens.primaryAccent.withValues(alpha: 0.15),
                                              borderRadius: BorderRadius.circular(5),
                                            ),
                                            child: Text(
                                              'ADMIN',
                                              style: TextStyle(
                                                color: tokens.primaryAccent,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (u.email?.isNotEmpty == true)
                                      Text(
                                        u.email!,
                                        style: TextStyle(color: tokens.textMuted, fontSize: 12),
                                      ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: () async {
                                  await ctrl.api.adminChangeAdminStatus(
                                    userId: u.id,
                                    isAdmin: !u.admin,
                                  );
                                  _load();
                                },
                                child: Text(
                                  u.admin
                                      ? (isZh ? '取消超管' : 'Demote')
                                      : (isZh ? '设为超管' : 'Make Admin'),
                                ),
                              ),
                              IconButton(
                                tooltip: isZh ? '重置密码' : 'Reset Password',
                                onPressed: () => _showResetPasswordDialog(u),
                                icon: const Icon(Icons.password_rounded, size: 19),
                              ),
                              IconButton(
                                tooltip: isZh ? '注销用户' : 'Deactivate',
                                onPressed: () async {
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: Text(isZh ? '注销用户？' : 'Deactivate User?'),
                                      content: Text(
                                        isZh
                                            ? '确定注销「${u.name}」吗？该账号将无法继续登录。'
                                            : 'Deactivate "${u.name}"? They will no longer be able to log in.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.of(ctx).pop(false),
                                          child: Text(isZh ? '取消' : 'Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.of(ctx).pop(true),
                                          child: Text(isZh ? '确定' : 'Confirm'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (ok == true) {
                                    await ctrl.api.adminDeactivateUser(u.id);
                                    _load();
                                  }
                                },
                                icon: Icon(
                                  Icons.person_off_outlined,
                                  size: 19,
                                  color: tokens.errorColor,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Image Moderation
// ---------------------------------------------------------------------------

class _AdminModerationPane extends StatefulWidget {
  const _AdminModerationPane();

  @override
  State<_AdminModerationPane> createState() => _AdminModerationPaneState();
}

class _AdminModerationPaneState extends State<_AdminModerationPane> {
  static const List<int> _pendingStatuses = [3, 1, 2, 0];

  String _mode = 'pending';
  bool _loading = true;
  bool _submitting = false;
  List<MoeflowFile> _files = const [];
  final Set<String> _unsafeIds = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  List<int> get _statuses => switch (_mode) {
        'safe' => const [4],
        'unsafe' => const [5],
        _ => _pendingStatuses,
      };

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _unsafeIds.clear();
    });
    try {
      final ctrl = MoeflowScope.read(context);
      final res = await ctrl.api.adminListFiles(safeStatuses: _statuses, limit: 40);
      if (!mounted) return;
      setState(() => _files = res.items);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitReview() async {
    setState(() => _submitting = true);
    try {
      final ctrl = MoeflowScope.read(context);
      final safeIds = _files
          .where((f) => !_unsafeIds.contains(f.id))
          .map((f) => f.id)
          .toList();
      await ctrl.api.adminSafeCheckFiles(
        safeFileIds: safeIds,
        unsafeFileIds: _unsafeIds.toList(),
      );
      await _load();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'pending', label: Text(isZh ? '待审' : 'Pending')),
                  ButtonSegment(value: 'safe', label: Text(isZh ? '安全' : 'Safe')),
                  ButtonSegment(value: 'unsafe', label: Text(isZh ? '已屏蔽' : 'Blocked')),
                ],
                selected: {_mode},
                onSelectionChanged: (sel) {
                  setState(() => _mode = sel.first);
                  _load();
                },
              ),
              const Spacer(),
              if (_mode != 'unsafe' && _files.isNotEmpty)
                MoeflowGradientButton(
                  label: isZh ? '提交审核结果' : 'Submit Review',
                  icon: Icons.check_rounded,
                  compact: true,
                  isLoading: _submitting,
                  onPressed: _submitting ? null : _submitReview,
                ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _files.isEmpty
                  ? MoeflowEmptyOrErrorView(
                      icon: Icons.verified_user_outlined,
                      title: isZh ? '当前分类下暂无图片' : 'No images in this queue',
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(16),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 210,
                        mainAxisExtent: 235,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: _files.length,
                      itemBuilder: (_, idx) {
                        final f = _files[idx];
                        final markedUnsafe = _unsafeIds.contains(f.id) || f.isBlocked;
                        final rawPreview = f.safeCheckUrl.isNotEmpty ? f.safeCheckUrl : f.coverUrl;
                        final imgUrl = ctrl.api.resolveUrl(rawPreview);
                        return InkWell(
                          onTap: () {
                            setState(() {
                              if (_unsafeIds.contains(f.id)) {
                                _unsafeIds.remove(f.id);
                              } else {
                                _unsafeIds.add(f.id);
                              }
                            });
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            decoration: BoxDecoration(
                              color: tokens.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: markedUnsafe ? tokens.errorColor : tokens.successColor,
                                width: 2,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(10),
                                    ),
                                    child: imgUrl.isNotEmpty
                                        ? CachedNetworkImage(
                                            cacheManager: MoeflowImageCacheManager.instance,
                                            imageUrl: imgUrl,
                                            fit: BoxFit.cover,
                                          )
                                        : Center(
                                            child: Icon(
                                              Icons.image_not_supported_outlined,
                                              color: tokens.textMuted,
                                            ),
                                          ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          f.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: tokens.textPrimary,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        markedUnsafe
                                            ? (isZh ? '屏蔽' : 'Block')
                                            : (isZh ? '放行' : 'Safe'),
                                        style: TextStyle(
                                          color: markedUnsafe
                                              ? tokens.errorColor
                                              : tokens.successColor,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 4. All-Site Teams Management
// ---------------------------------------------------------------------------

class _AdminTeamsPane extends StatefulWidget {
  const _AdminTeamsPane();

  @override
  State<_AdminTeamsPane> createState() => _AdminTeamsPaneState();
}

class _AdminTeamsPaneState extends State<_AdminTeamsPane> {
  bool _loading = true;
  List<AdminTeamSummary> _teams = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final ctrl = MoeflowScope.read(context);
      final list = await ctrl.api.adminListTeams();
      if (!mounted) return;
      setState(() => _teams = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;

    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_teams.isEmpty) {
      return MoeflowEmptyOrErrorView(
        icon: Icons.groups_outlined,
        title: isZh ? '全站暂无团队' : 'No teams found',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _teams.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, idx) {
        final t = _teams[idx];
        return MoeflowPrismCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.name,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isZh
                          ? '项目集 ${t.projectSetCount} · 项目 ${t.projectCount} · 页稿 ${t.imageCount}'
                          : 'Sets ${t.projectSetCount} · Projects ${t.projectCount} · Images ${t.imageCount}',
                      style: TextStyle(color: tokens.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: isZh ? '删除团队' : 'Delete Team',
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(isZh ? '删除团队？' : 'Delete Team?'),
                      content: Text(isZh ? '确定删除团队「${t.name}」吗？' : 'Delete team "${t.name}"?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: Text(isZh ? '取消' : 'Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          child: Text(isZh ? '删除' : 'Delete'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await ctrl.api.adminDeleteTeam(t.id);
                    _load();
                  }
                },
                icon: Icon(Icons.delete_outline_rounded, color: tokens.errorColor),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 5. Contribution Stats
// ---------------------------------------------------------------------------

class _AdminContributionsPane extends StatefulWidget {
  const _AdminContributionsPane();

  @override
  State<_AdminContributionsPane> createState() => _AdminContributionsPaneState();
}

class _AdminContributionsPaneState extends State<_AdminContributionsPane> {
  bool _loading = true;
  List<AdminContributionStat> _rows = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await MoeflowScope.read(context).api.adminGetContributionStats();
      if (!mounted) return;
      setState(() => _rows = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;

    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_rows.isEmpty) {
      return MoeflowEmptyOrErrorView(
        icon: Icons.bar_chart_rounded,
        title: isZh ? '暂无贡献记录' : 'No contribution records',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _rows.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, idx) {
        final r = _rows[idx];
        return MoeflowPrismCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.name,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (r.email.isNotEmpty)
                      Text(r.email, style: TextStyle(color: tokens.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              Text(
                isZh
                    ? '翻 ${r.translatorCount} · 校 ${r.proofreaderCount} · 嵌 ${r.typesetterCount} · 总 ${r.total}'
                    : 'TL ${r.translatorCount} · PR ${r.proofreaderCount} · TS ${r.typesetterCount} · All ${r.total}',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 6. Invite Codes
// ---------------------------------------------------------------------------

class _AdminInviteCodesPane extends StatefulWidget {
  const _AdminInviteCodesPane();

  @override
  State<_AdminInviteCodesPane> createState() => _AdminInviteCodesPaneState();
}

class _AdminInviteCodesPaneState extends State<_AdminInviteCodesPane> {
  bool _loading = true;
  List<AdminInviteCode> _codes = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await MoeflowScope.read(context).api.adminListInvitationCodes();
      if (!mounted) return;
      setState(() => _codes = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createInviteCode() async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    final teams = await ctrl.api.adminListTeams();
    if (!mounted || teams.isEmpty) return;

    var selectedTeamId = teams.first.id;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(isZh ? '生成注册邀请码' : 'Create Invite Code'),
          content: DropdownButtonFormField<String>(
            initialValue: selectedTeamId,
            items: [
              for (final t in teams)
                DropdownMenuItem(value: t.id, child: Text(t.name)),
            ],
            onChanged: (v) {
              if (v != null) setModalState(() => selectedTeamId = v);
            },
            decoration: InputDecoration(labelText: isZh ? '自动加入团队' : 'Auto-Join Team'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(isZh ? '取消' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                await ctrl.api.adminCreateInvitationCode(teamId: selectedTeamId);
                if (ctx.mounted) Navigator.of(ctx).pop();
                _load();
              },
              child: Text(isZh ? '生成' : 'Create'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Text(
                isZh ? '共 ${_codes.length} 条邀请码' : '${_codes.length} Invite Codes',
                style: TextStyle(color: tokens.textSecondary, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              MoeflowGradientButton(
                label: isZh ? '新建邀请码' : 'Create Code',
                icon: Icons.add_rounded,
                compact: true,
                onPressed: _createInviteCode,
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  itemCount: _codes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final c = _codes[idx];
                    return MoeflowPrismCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SelectableText(
                                  c.code,
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  '${c.teamName} · ${isZh ? '已用' : 'Used'} ${c.useCount}',
                                  style: TextStyle(color: tokens.textMuted, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: isZh ? '复制' : 'Copy',
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: c.code));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(isZh ? '已复制邀请码' : 'Copied')),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded, size: 18),
                          ),
                          Switch(
                            value: c.enabled,
                            onChanged: (val) async {
                              await ctrl.api.adminEditInvitationCode(
                                inviteId: c.id,
                                enabled: val,
                              );
                              _load();
                            },
                          ),
                          IconButton(
                            onPressed: () async {
                              await ctrl.api.adminDeleteInvitationCode(c.id);
                              _load();
                            },
                            icon: Icon(Icons.delete_outline_rounded, color: tokens.errorColor),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 7. Site Notices Management
// ---------------------------------------------------------------------------

class _AdminNoticesPane extends StatefulWidget {
  const _AdminNoticesPane();

  @override
  State<_AdminNoticesPane> createState() => _AdminNoticesPaneState();
}

class _AdminNoticesPaneState extends State<_AdminNoticesPane> {
  bool _loading = true;
  List<MoeflowNotice> _notices = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await MoeflowScope.read(context).api.adminListNotices();
      if (!mounted) return;
      setState(() => _notices = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor([MoeflowNotice? existing]) async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final bodyCtrl = TextEditingController(text: existing?.content ?? '');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          existing == null
              ? (isZh ? '发布站点公告' : 'Publish Notice')
              : (isZh ? '编辑站点公告' : 'Edit Notice'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: InputDecoration(labelText: isZh ? '标题' : 'Title'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: bodyCtrl,
              maxLines: 4,
              decoration: InputDecoration(labelText: isZh ? '公告正文' : 'Content'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isZh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (existing == null) {
                await ctrl.api.adminCreateNotice(
                  title: titleCtrl.text,
                  content: bodyCtrl.text,
                );
              } else {
                await ctrl.api.adminEditNotice(
                  noticeId: existing.id,
                  title: titleCtrl.text,
                  content: bodyCtrl.text,
                );
              }
              if (ctx.mounted) Navigator.of(ctx).pop();
              await _load();
              await ctrl.refreshNotices();
            },
            child: Text(isZh ? '保存' : 'Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Text(
                isZh ? '全部公告 (${_notices.length})' : 'All Notices (${_notices.length})',
                style: TextStyle(color: tokens.textSecondary, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              MoeflowGradientButton(
                label: isZh ? '发布公告' : 'New Notice',
                icon: Icons.add_rounded,
                compact: true,
                onPressed: () => _openEditor(),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  itemCount: _notices.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final n = _notices[idx];
                    return MoeflowPrismCard(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  n.title,
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  n.content,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: tokens.textSecondary, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: n.enabled,
                            onChanged: (val) async {
                              await ctrl.api.adminEditNotice(noticeId: n.id, enabled: val);
                              _load();
                            },
                          ),
                          IconButton(
                            onPressed: () => _openEditor(n),
                            icon: const Icon(Icons.edit_outlined, size: 19),
                          ),
                          IconButton(
                            onPressed: () async {
                              await ctrl.api.adminDeleteNotice(n.id);
                              _load();
                            },
                            icon: Icon(Icons.delete_outline_rounded, color: tokens.errorColor),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 8. Site Settings
// ---------------------------------------------------------------------------

class _AdminSiteSettingsPane extends StatefulWidget {
  const _AdminSiteSettingsPane();

  @override
  State<_AdminSiteSettingsPane> createState() => _AdminSiteSettingsPaneState();
}

class _AdminSiteSettingsPaneState extends State<_AdminSiteSettingsPane> {
  bool _loading = true;
  bool _saving = false;
  AdminSiteSetting? _setting;

  bool _onlyAdminCreateTeam = false;
  bool _blueskyAnonymous = true;
  final TextEditingController _autoJoinCtrl = TextEditingController();
  final TextEditingController _proxyCtrl = TextEditingController();
  final TextEditingController _bskyHandleCtrl = TextEditingController();
  final TextEditingController _bskyPwdCtrl = TextEditingController();
  final TextEditingController _twAuthCtrl = TextEditingController();
  final TextEditingController _twCt0Ctrl = TextEditingController();
  final TextEditingController _pixivCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _autoJoinCtrl.dispose();
    _proxyCtrl.dispose();
    _bskyHandleCtrl.dispose();
    _bskyPwdCtrl.dispose();
    _twAuthCtrl.dispose();
    _twCt0Ctrl.dispose();
    _pixivCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final s = await MoeflowScope.read(context).api.adminGetSiteSetting();
      if (!mounted) return;
      setState(() {
        _setting = s;
        _onlyAdminCreateTeam = s.onlyAllowAdminCreateTeam;
        _blueskyAnonymous = s.blueskyAnonymous;
        _autoJoinCtrl.text = s.autoJoinTeamIds.join('\n');
        _proxyCtrl.text = s.downloadProxy;
        _bskyHandleCtrl.text = s.blueskyHandle;
        _bskyPwdCtrl.text = s.blueskyAppPassword;
        _twAuthCtrl.text = s.twitterAuth;
        _twCt0Ctrl.text = s.twitterCt0;
        _pixivCtrl.text = s.pixivSession;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    setState(() => _saving = true);
    try {
      final teamIds = _autoJoinCtrl.text
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList();
      final updated = AdminSiteSetting(
        onlyAllowAdminCreateTeam: _onlyAdminCreateTeam,
        autoJoinTeamIds: teamIds,
        downloadProxy: _proxyCtrl.text.trim(),
        blueskyAnonymous: _blueskyAnonymous,
        blueskyHandle: _bskyHandleCtrl.text.trim(),
        blueskyAppPassword: _bskyPwdCtrl.text.trim(),
        twitterAuth: _twAuthCtrl.text.trim(),
        twitterCt0: _twCt0Ctrl.text.trim(),
        pixivSession: _pixivCtrl.text.trim(),
        llmPresets: _setting?.llmPresets ?? const [],
      );
      await ctrl.api.adminUpdateSiteSetting(updated);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isZh ? '站点设置已保存' : 'Site settings saved')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final isZh = ctrl.isZh;

    if (_loading) return const Center(child: CircularProgressIndicator());

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(isZh ? '仅管理员可创建团队' : 'Only Admins Can Create Teams'),
          value: _onlyAdminCreateTeam,
          onChanged: (v) => setState(() => _onlyAdminCreateTeam = v),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _autoJoinCtrl,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: isZh ? '新用户自动加入团队 ID（每行一个）' : 'Auto-Join Team IDs (one per line)',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _proxyCtrl,
          decoration: InputDecoration(
            labelText: isZh ? '社媒抓图代理 (HTTP/SOCKS5 Proxy)' : 'Media Download Proxy',
          ),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(isZh ? 'Bluesky 匿名抓取' : 'Bluesky Anonymous Fetch'),
          value: _blueskyAnonymous,
          onChanged: (v) => setState(() => _blueskyAnonymous = v),
        ),
        if (!_blueskyAnonymous) ...[
          TextField(
            controller: _bskyHandleCtrl,
            decoration: const InputDecoration(labelText: 'Bluesky Handle'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _bskyPwdCtrl,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Bluesky App Password'),
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          controller: _twAuthCtrl,
          decoration: const InputDecoration(labelText: 'X / Twitter auth_token'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _twCt0Ctrl,
          decoration: const InputDecoration(labelText: 'X / Twitter ct0'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _pixivCtrl,
          decoration: const InputDecoration(labelText: 'Pixiv PHPSESSID'),
        ),
        const SizedBox(height: 18),
        MoeflowGradientButton(
          label: isZh ? '保存站点设置' : 'Save Site Settings',
          icon: Icons.save_outlined,
          isLoading: _saving,
          expanded: true,
          onPressed: _saving ? null : _save,
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 9. Action & Error Logs
// ---------------------------------------------------------------------------

class _AdminLogsPane extends StatefulWidget {
  const _AdminLogsPane();

  @override
  State<_AdminLogsPane> createState() => _AdminLogsPaneState();
}

class _AdminLogsPaneState extends State<_AdminLogsPane> {
  String _tab = 'actions';
  bool _loading = true;
  List<AdminActionLog> _actions = const [];
  List<AdminErrorLog> _errors = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final api = MoeflowScope.read(context).api;
      if (_tab == 'actions') {
        final list = await api.adminGetActionLogs();
        if (mounted) setState(() => _actions = list);
      } else {
        final list = await api.adminGetErrorLogs();
        if (mounted) setState(() => _errors = list);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'actions', label: Text(isZh ? '操作日志' : 'Action Logs')),
                  ButtonSegment(value: 'errors', label: Text(isZh ? '错误日志' : 'Error Logs')),
                ],
                selected: {_tab},
                onSelectionChanged: (sel) {
                  setState(() => _tab = sel.first);
                  _load();
                },
              ),
              const Spacer(),
              IconButton(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _tab == 'actions'
                  ? ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: _actions.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (_, idx) {
                        final a = _actions[idx];
                        return MoeflowPrismCard(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    '${a.userName} · ${a.actionType}',
                                    style: TextStyle(
                                      color: tokens.textPrimary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${a.method} ${a.statusCode}',
                                    style: TextStyle(color: tokens.textMuted, fontSize: 12),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${a.path}${a.resourceName.isNotEmpty ? ' · ${a.resourceName}' : ''}',
                                style: TextStyle(color: tokens.textSecondary, fontSize: 12),
                              ),
                            ],
                          ),
                        );
                      },
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: _errors.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (_, idx) {
                        final e = _errors[idx];
                        return MoeflowPrismCard(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${e.errorClass} (${e.statusCode})',
                                      style: TextStyle(
                                        color: e.resolved
                                            ? tokens.successColor
                                            : tokens.errorColor,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      e.errorMessage,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: tokens.textPrimary,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    Text(
                                      '${e.method} ${e.path}',
                                      style: TextStyle(color: tokens.textMuted, fontSize: 11.5),
                                    ),
                                  ],
                                ),
                              ),
                              if (!e.resolved)
                                TextButton(
                                  onPressed: () async {
                                    await ctrl.api.adminResolveErrorLog(
                                      logId: e.id,
                                      resolved: true,
                                    );
                                    _load();
                                  },
                                  child: Text(isZh ? '标记解决' : 'Resolve'),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
