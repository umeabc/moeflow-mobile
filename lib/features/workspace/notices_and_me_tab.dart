import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/desktop/desktop_tray_service.dart';
import '../../core/models/editor_shortcuts.dart';
import '../../core/models/moeflow_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../core/update/app_update_service.dart';
import '../../shared/widgets/editor_shortcuts_dialog.dart';
import '../../shared/widgets/moeflow_avatar.dart';
import '../../shared/widgets/moeflow_chrome.dart';
import '../../shared/widgets/theme_picker_sheet.dart';
import '../admin/admin_console_screen.dart';

class NoticesAndMeTab extends StatefulWidget {
  const NoticesAndMeTab({super.key});

  @override
  State<NoticesAndMeTab> createState() => _NoticesAndMeTabState();
}

class _NoticesAndMeTabState extends State<NoticesAndMeTab> {
  final AppUpdateService _updateService = AppUpdateService();
  bool _checkingUpdate = false;
  bool _uploadingAvatar = false;
  AppUpdateCheckResult? _updateResult;
  String? _updateError;

  Future<void> _pickAndUploadAvatar(MoeflowAppController ctrl) async {
    final user = ctrl.currentUser;
    if (user == null || _uploadingAvatar) return;
    final isZh = ctrl.isZh;
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 88,
    );
    if (picked == null || !mounted) return;

    setState(() => _uploadingAvatar = true);
    try {
      final bytes = await picked.readAsBytes();
      await ctrl.api.uploadAvatar(
        type: 'user',
        id: user.id,
        bytes: bytes,
        filename: picked.name,
      );
      await ctrl.refreshCurrentUser();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isZh ? '头像已更新' : 'Avatar updated')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _createDesktopShortcut(MoeflowAppController ctrl) async {
    final isZh = ctrl.isZh;
    try {
      final path = await DesktopTrayService.instance.createDesktopShortcut();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh ? '桌面快捷方式已创建：$path' : 'Desktop shortcut created: $path',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _showCloseBehaviorDialog(MoeflowAppController ctrl) async {
    final isZh = ctrl.isZh;
    final tokens = MoeflowThemeTokens.of(context);
    final picked = await showDialog<DesktopCloseBehavior>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(isZh ? '关闭 PC 窗口时' : 'When Closing Window'),
        children: [
          for (final behavior in DesktopCloseBehavior.values)
            ListTile(
              leading: Icon(
                ctrl.desktopCloseBehavior == behavior
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: ctrl.desktopCloseBehavior == behavior
                    ? tokens.primaryAccent
                    : tokens.textSecondary,
              ),
              title: Text(behavior.label(isZh)),
              onTap: () => Navigator.of(ctx).pop(behavior),
            ),
        ],
      ),
    );
    if (picked != null) {
      await ctrl.setDesktopCloseBehavior(picked);
    }
  }

  Future<void> _openExternalUrl(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _checkForUpdates() async {
    setState(() {
      _checkingUpdate = true;
      _updateError = null;
    });
    try {
      final ctrl = MoeflowScope.read(context);
      _updateService.updateHttpProxy(ctrl.httpProxy);
      final result = await _updateService.checkForUpdate();
      if (!mounted) return;
      setState(() => _updateResult = result);
      if (result.hasUpdate && mounted) {
        await _showUpdateDetailsDialog(result);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _updateError = e.toString());
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _showUpdateDetailsDialog(AppUpdateCheckResult result) async {
    final isZh = MoeflowScope.read(context).isZh;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          result.hasUpdate
              ? (isZh ? '发现新版本 ${result.tagName}' : 'Update Available: ${result.tagName}')
              : (isZh ? '已是最新版本' : 'Up to Date'),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isZh
                    ? '当前版本：v${result.currentVersion}\n最新版本：${result.tagName}'
                    : 'Current: v${result.currentVersion}\nLatest: ${result.tagName}',
              ),
              if (result.releaseNotes.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  result.releaseNotes.trim(),
                  style: const TextStyle(fontSize: 12.5, height: 1.4),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isZh ? '关闭' : 'Close'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _openExternalUrl(context, result.releaseUrl);
            },
            child: Text(isZh ? '查看 Release 页面' : 'Open Release Page'),
          ),
          if (result.preferredDownloadUrl.isNotEmpty &&
              result.preferredDownloadUrl != result.releaseUrl)
            FilledButton.icon(
              onPressed: () {
                Navigator.of(ctx).pop();
                _openExternalUrl(context, result.preferredDownloadUrl);
              },
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(
                isZh
                    ? '下载 ${result.preferredAssetName}'
                    : 'Download ${result.preferredAssetName}',
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showEditProfileDialog(BuildContext context, MoeflowAppController ctrl) async {
    final user = ctrl.currentUser;
    if (user == null) return;
    final nameCtrl = TextEditingController(text: user.name);
    final sigCtrl = TextEditingController(text: user.signature);
    final isZh = ctrl.isZh;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        var saving = false;
        String? err;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              title: Text(isZh ? '编辑个人资料' : 'Edit Profile'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (err != null) ...[
                    Text(err!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(labelText: isZh ? '用户名' : 'Username'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: sigCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(labelText: isZh ? '个性签名' : 'Bio / Signature'),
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
                            await ctrl.api.updateProfile(
                              name: nameCtrl.text,
                              signature: sigCtrl.text,
                              locale: user.localeId,
                            );
                            await ctrl.refreshCurrentUser();
                            if (ctx.mounted) Navigator.of(ctx).pop();
                          } catch (e) {
                            setModalState(() {
                              saving = false;
                              err = e.toString();
                            });
                          }
                        },
                  child: Text(isZh ? '保存' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showChangePasswordDialog(BuildContext context, MoeflowAppController ctrl) async {
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final isZh = ctrl.isZh;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        var saving = false;
        String? err;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              title: Text(isZh ? '修改密码' : 'Change Password'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (err != null) ...[
                    Text(err!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    controller: oldCtrl,
                    obscureText: true,
                    decoration: InputDecoration(labelText: isZh ? '当前密码' : 'Current Password'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: newCtrl,
                    obscureText: true,
                    decoration: InputDecoration(labelText: isZh ? '新密码（至少6位）' : 'New Password (min 6)'),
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
                            await ctrl.api.changePassword(
                              oldPassword: oldCtrl.text,
                              newPassword: newCtrl.text,
                            );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            await ctrl.logout();
                          } catch (e) {
                            setModalState(() {
                              saving = false;
                              err = e.toString();
                            });
                          }
                        },
                  child: Text(isZh ? '确认并重新登录' : 'Update & Re-login'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final user = ctrl.currentUser;
    final isZh = ctrl.isZh;
    final unreadIds = ctrl.notices.where((n) => !n.read).map((n) => n.id).toList();
    final isSiteAdmin = user?.admin == true;
    final screenSize = MediaQuery.sizeOf(context);
    final isWideLandscape = screenSize.width >= 760 && screenSize.width > screenSize.height;
    final resolvedAvatarUrl = ctrl.api.resolveUrl(user?.avatar);

    String updateSubtitle() {
      if (_checkingUpdate) {
        return isZh
            ? '正在检查 GitHub 最新版本… (当前 v${AppBuildInfo.currentVersion})'
            : 'Checking for updates… (current v${AppBuildInfo.currentVersion})';
      }
      if (_updateError != null) {
        return isZh
            ? '检查更新失败（点击重试） · 当前 v${AppBuildInfo.currentVersion}'
            : 'Update check failed (tap to retry) · v${AppBuildInfo.currentVersion}';
      }
      final res = _updateResult;
      if (res != null) {
        if (res.hasUpdate) {
          return isZh
              ? '发现新版本 ${res.tagName}（当前 v${res.currentVersion}）'
              : 'New version ${res.tagName} available (current v${res.currentVersion})';
        }
        return isZh
            ? '已是最新版本 v${res.currentVersion}'
            : 'Up to date (v${res.currentVersion})';
      }
      return isZh
          ? '当前版本 v${AppBuildInfo.currentVersion} · 点击检查线上更新'
          : 'Current v${AppBuildInfo.currentVersion} · Tap to check online';
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(isZh ? '我的与通知' : 'Account & Notices'),
        actions: [
          IconButton(
            onPressed: ctrl.refreshNotices,
            tooltip: isZh ? '刷新通知' : 'Refresh notices',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          // Profile Card
          MoeflowPrismCard(
            showTopRibbon: true,
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    InkWell(
                      key: const Key('account_avatar_btn'),
                      onTap: isWideLandscape ? () => _pickAndUploadAvatar(ctrl) : null,
                      borderRadius: BorderRadius.circular(32),
                      child: MoeflowAvatar(
                        key: const Key('account_profile_avatar'),
                        name: user?.name ?? 'M',
                        resolvedAvatarUrl: resolvedAvatarUrl,
                        radius: 28,
                        fontSize: 22,
                      ),
                    ),
                    if (_uploadingAvatar)
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        ),
                      )
                    else if (isWideLandscape)
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: InkWell(
                          onTap: () => _pickAndUploadAvatar(ctrl),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: tokens.primaryAccent,
                              shape: BoxShape.circle,
                              border: Border.all(color: tokens.surface, width: 1.6),
                            ),
                            child: const Icon(
                              Icons.camera_alt_outlined,
                              size: 12,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              user?.name ?? '—',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (user?.admin == true) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: tokens.primaryAccent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'ADMIN',
                                style: TextStyle(
                                  color: tokens.primaryAccent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        user?.signature.trim().isNotEmpty == true
                            ? user!.signature
                            : ctrl.serverConfig.origin,
                        style: TextStyle(color: tokens.textSecondary, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                if (isWideLandscape)
                  OutlinedButton.icon(
                    key: const Key('account_change_avatar_btn'),
                    onPressed: _uploadingAvatar ? null : () => _pickAndUploadAvatar(ctrl),
                    icon: const Icon(Icons.photo_camera_outlined, size: 16),
                    label: Text(isZh ? '更换头像' : 'Avatar'),
                  ),
                if (isWideLandscape) const SizedBox(width: 6),
                IconButton(
                  onPressed: () => _showEditProfileDialog(context, ctrl),
                  icon: const Icon(Icons.edit_outlined),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Admin Backend Portal (Site Administrators ONLY)
          if (isSiteAdmin) ...[
            MoeflowPrismCard(
              key: const Key('admin_backend_entry_card'),
              padding: EdgeInsets.zero,
              isSelected: true,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AdminConsoleScreen(),
                ),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: tokens.primaryAccent.withValues(alpha: 0.14),
                  child: Icon(
                    Icons.admin_panel_settings_rounded,
                    color: tokens.primaryAccent,
                  ),
                ),
                title: Row(
                  children: [
                    Text(
                      isZh ? '站点管理后台' : 'Site Admin Console',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: tokens.primaryAccent,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Text(
                        'ADMIN',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Text(
                  isZh
                      ? '系统状态 · 用户与权限 · 图片审核 · 团队 · 邀请码 · 公告 · 站点设置 · 日志'
                      : 'System Status · Users · Moderation · Teams · Invites · Notices · Settings · Logs',
                  style: TextStyle(color: tokens.textSecondary, fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Appearance, Palette, Update Check & Tools Card
          MoeflowPrismCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  key: const Key('online_update_check_tile'),
                  leading: Icon(
                    _updateResult?.hasUpdate == true
                        ? Icons.system_update_alt_rounded
                        : Icons.update_rounded,
                    color: _updateResult?.hasUpdate == true
                        ? tokens.successColor
                        : tokens.primaryAccent,
                  ),
                  title: Text(isZh ? '在线检查更新' : 'Check for Updates'),
                  subtitle: Text(updateSubtitle()),
                  trailing: _checkingUpdate
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : _updateResult?.hasUpdate == true
                          ? FilledButton.tonal(
                              onPressed: () => _showUpdateDetailsDialog(_updateResult!),
                              child: Text(isZh ? '去更新' : 'Update'),
                            )
                          : const Icon(Icons.refresh_rounded, size: 19),
                  onTap: _checkingUpdate ? null : _checkForUpdates,
                ),
                Divider(height: 1, color: tokens.border),
                ListTile(
                  leading: Icon(Icons.palette_outlined, color: tokens.primaryAccent),
                  title: Text(isZh ? '主题配色与语言' : 'Theme Palette & Language'),
                  subtitle: Text(
                    '${ctrl.palette.label(ctrl.localeCode)} · ${ctrl.isZh ? '简体中文' : 'English'}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => ThemePickerSheet.show(
                    context,
                    currentPalette: ctrl.palette,
                    currentThemeMode: ctrl.themeMode,
                    currentLocaleCode: ctrl.localeCode,
                    onPaletteChanged: ctrl.setPalette,
                    onThemeModeChanged: ctrl.setThemeMode,
                    onLocaleChanged: ctrl.setLocaleCode,
                  ),
                ),
                if (isWideLandscape) ...[
                  Divider(height: 1, color: tokens.border),
                  ListTile(
                    key: const Key('open_shortcut_settings_tile'),
                    leading: Icon(Icons.keyboard_alt_outlined, color: tokens.primaryAccent),
                    title: Text(isZh ? 'PC 编辑器快捷键设置' : 'PC Editor Keyboard Shortcuts'),
                    subtitle: Text(
                      isZh
                          ? '切换标号：${ctrl.editorShortcuts.bindingFor(EditorShortcutAction.nextMarker).displayLabel} / ${ctrl.editorShortcuts.bindingFor(EditorShortcutAction.prevMarker).displayLabel} · 翻页：${ctrl.editorShortcuts.bindingFor(EditorShortcutAction.prevPage).displayLabel} / ${ctrl.editorShortcuts.bindingFor(EditorShortcutAction.nextPage).displayLabel}'
                          : 'Markers: ${ctrl.editorShortcuts.bindingFor(EditorShortcutAction.nextMarker).displayLabel} / ${ctrl.editorShortcuts.bindingFor(EditorShortcutAction.prevMarker).displayLabel} · Pages: ${ctrl.editorShortcuts.bindingFor(EditorShortcutAction.prevPage).displayLabel} / ${ctrl.editorShortcuts.bindingFor(EditorShortcutAction.nextPage).displayLabel}',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => EditorShortcutsDialog.show(context),
                  ),
                  Divider(height: 1, color: tokens.border),
                  ListTile(
                    key: const Key('desktop_close_behavior_tile'),
                    leading: Icon(Icons.close_fullscreen_rounded, color: tokens.primaryAccent),
                    title: Text(isZh ? '关闭窗口与托盘行为' : 'Close & System Tray Behavior'),
                    subtitle: Text(ctrl.desktopCloseBehavior.label(isZh)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showCloseBehaviorDialog(ctrl),
                  ),
                  Divider(height: 1, color: tokens.border),
                  ListTile(
                    key: const Key('create_desktop_shortcut_tile'),
                    leading: Icon(Icons.add_to_home_screen_outlined, color: tokens.primaryAccent),
                    title: Text(isZh ? '创建桌面快捷方式' : 'Create Desktop Shortcut'),
                    subtitle: Text(
                      isZh
                          ? '在系统桌面创建 MoeFlow 启动快捷方式（便携版推荐）'
                          : 'Create a MoeFlow launcher shortcut on Desktop',
                    ),
                    trailing: const Icon(Icons.shortcut_rounded, size: 19),
                    onTap: () => _createDesktopShortcut(ctrl),
                  ),
                ],
                Divider(height: 1, color: tokens.border),
                if (ctrl.isIrohaMod) ...[
                  ListTile(
                    leading: Icon(Icons.extension_outlined, color: tokens.focusRing),
                    title: Text(isZh ? '下载 LabelPlus PS 嵌字脚本' : 'Download LabelPlus PS Script'),
                    subtitle: Text(ctrl.serverConfig.psScriptDownloadUrl('labelplus')),
                    trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                    onTap: () => _openExternalUrl(
                      context,
                      ctrl.serverConfig.psScriptDownloadUrl('labelplus'),
                    ),
                  ),
                  Divider(height: 1, color: tokens.border),
                  ListTile(
                    leading: Icon(Icons.auto_fix_high_outlined, color: tokens.authorMarkerColor),
                    title: Text(isZh ? '下载 LLM 自动去字脚本' : 'Download LLM Inpaint PS Script'),
                    subtitle: Text(ctrl.serverConfig.psScriptDownloadUrl('llm')),
                    trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                    onTap: () => _openExternalUrl(
                      context,
                      ctrl.serverConfig.psScriptDownloadUrl('llm'),
                    ),
                  ),
                  Divider(height: 1, color: tokens.border),
                ],
                ListTile(
                  leading: const Icon(Icons.password_rounded),
                  title: Text(isZh ? '修改密码' : 'Change Password'),
                  onTap: () => _showChangePasswordDialog(context, ctrl),
                ),
                Divider(height: 1, color: tokens.border),
                ListTile(
                  leading: Icon(Icons.logout_rounded, color: tokens.errorColor),
                  title: Text(
                    isZh ? '切换服务器 / 退出登录' : 'Switch Server / Log Out',
                    style: TextStyle(color: tokens.errorColor, fontWeight: FontWeight.w600),
                  ),
                  onTap: ctrl.logout,
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // Site Notices Section (irohamod)
          if (ctrl.isIrohaMod) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isZh ? '站点公告 (${ctrl.notices.length})' : 'Site Notices (${ctrl.notices.length})',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (unreadIds.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => ctrl.markNoticesRead(unreadIds),
                    icon: const Icon(Icons.done_all_rounded, size: 17),
                    label: Text(isZh ? '全部标为已读' : 'Mark all read'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (ctrl.notices.isEmpty)
              MoeflowPrismCard(
                child: Text(
                  isZh ? '暂无站点公告' : 'No site announcements.',
                  style: TextStyle(color: tokens.textMuted),
                ),
              )
            else
              for (final MoeflowNotice notice in ctrl.notices) ...[
                MoeflowPrismCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  isSelected: !notice.read,
                  onTap: notice.read ? null : () => ctrl.markNoticesRead([notice.id]),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (!notice.read) ...[
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: tokens.primaryAccent,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Text(
                              notice.title,
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        notice.content,
                        style: TextStyle(color: tokens.textSecondary, fontSize: 13.5, height: 1.45),
                      ),
                    ],
                  ),
                ),
              ],
          ],
        ],
      ),
    );
  }
}
