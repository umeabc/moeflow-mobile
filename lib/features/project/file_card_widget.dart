import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/moeflow_models.dart';
import '../../core/network/moeflow_image_cache.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../shared/widgets/moeflow_chrome.dart';

class FileCardWidget extends StatelessWidget {
  const FileCardWidget({
    super.key,
    required this.file,
    required this.project,
    required this.onOpenEditor,
    required this.onFileUpdated,
    required this.onFileDeleted,
    this.gridMode = false,
    this.isSelected = false,
    this.onToggleSelect,
  });

  final MoeflowFile file;
  final MoeflowProject project;
  final VoidCallback onOpenEditor;
  final ValueChanged<MoeflowFile> onFileUpdated;
  final VoidCallback onFileDeleted;
  final bool gridMode;
  final bool isSelected;
  final ValueChanged<bool>? onToggleSelect;

  Future<void> _showRoleAndUndoSheet(BuildContext context) async {
    final ctrl = MoeflowScope.read(context);
    final isAdmin = ctrl.currentUser?.admin == true;
    final canEditTlPr = project.canEditTranslatorOrProofreader(isSiteAdmin: isAdmin);
    final canEditTs = project.canEditTypesetter(isSiteAdmin: isAdmin);
    final canEditAu = ctrl.isIrohaMod && project.canEditOriginalAuthor(isSiteAdmin: isAdmin);
    final canUndo = ctrl.isIrohaMod && project.canUndoCompletion(isSiteAdmin: isAdmin);
    final isZh = ctrl.isZh;
    final myName = ctrl.currentUser?.name ?? '';

    final tlCtrl = TextEditingController(text: file.translator);
    final prCtrl = TextEditingController(text: file.proofreader);
    final tsCtrl = TextEditingController(text: file.typesetter);
    final auCtrl = TextEditingController(text: file.originalAuthor);

    void appendName(TextEditingController c, String name) {
      if (name.trim().isEmpty) return;
      final parts = c.text
          .split(RegExp(r'[、,，]'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (!parts.contains(name.trim())) {
        parts.add(name.trim());
      }
      c.text = parts.join('、');
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        var saving = false;
        String? err;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final tokens = MoeflowThemeTokens.of(ctx);
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isZh ? '编辑署名 · ${file.name}' : 'Edit Credits · ${file.name}',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isZh ? '多人协作请用顿号「、」分隔' : 'Separate multiple collaborators with "、"',
                      style: TextStyle(color: tokens.textMuted, fontSize: 12),
                    ),
                    const SizedBox(height: 14),
                    if (err != null) ...[
                      Text(err!, style: TextStyle(color: tokens.errorColor, fontSize: 13)),
                      const SizedBox(height: 10),
                    ],
                    TextField(
                      controller: tlCtrl,
                      enabled: canEditTlPr,
                      decoration: InputDecoration(
                        labelText: isZh ? '翻译负责人' : 'Translator(s)',
                        suffixIcon: canEditTlPr && myName.isNotEmpty
                            ? TextButton(
                                onPressed: () => setModalState(() => appendName(tlCtrl, myName)),
                                child: Text(isZh ? '+我' : '+Me'),
                              )
                            : null,
                      ),
                    ),
                    if (project.withProofread) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: prCtrl,
                        enabled: canEditTlPr,
                        decoration: InputDecoration(
                          labelText: isZh ? '校对负责人' : 'Proofreader(s)',
                          suffixIcon: canEditTlPr && myName.isNotEmpty
                              ? TextButton(
                                  onPressed: () => setModalState(() => appendName(prCtrl, myName)),
                                  child: Text(isZh ? '+我' : '+Me'),
                                )
                              : null,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: tsCtrl,
                      enabled: canEditTs,
                      decoration: InputDecoration(
                        labelText: isZh ? '嵌字负责人' : 'Typesetter(s)',
                        suffixIcon: canEditTs && myName.isNotEmpty
                            ? TextButton(
                                onPressed: () => setModalState(() => appendName(tsCtrl, myName)),
                                child: Text(isZh ? '+我' : '+Me'),
                              )
                            : null,
                      ),
                    ),
                    if (project.withAuthor) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: auCtrl,
                        enabled: canEditAu,
                        decoration: InputDecoration(
                          labelText: isZh ? '原作者' : 'Original Author',
                        ),
                      ),
                    ],
                    if (canUndo &&
                        (file.proofreader.isNotEmpty ||
                            file.typesetter.isNotEmpty ||
                            file.originalAuthor.isNotEmpty)) ...[
                      const SizedBox(height: 14),
                      Text(
                        isZh ? '撤回完成标记（监理/管理员）' : 'Undo Completion (Coordinator/Admin)',
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (project.withProofread && file.proofreader.isNotEmpty)
                            OutlinedButton.icon(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      setModalState(() => saving = true);
                                      try {
                                        final updated = await ctrl.api.undoFileCompletion(
                                          fileId: file.id,
                                          proofreader: true,
                                        );
                                        onFileUpdated(updated);
                                        if (ctx.mounted) Navigator.of(ctx).pop();
                                      } catch (e) {
                                        setModalState(() {
                                          saving = false;
                                          err = e.toString();
                                        });
                                      }
                                    },
                              icon: const Icon(Icons.undo_rounded, size: 16),
                              label: Text(isZh ? '撤回校对' : 'Undo PR'),
                            ),
                          if (file.typesetter.isNotEmpty)
                            OutlinedButton.icon(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      setModalState(() => saving = true);
                                      try {
                                        final updated = await ctrl.api.undoFileCompletion(
                                          fileId: file.id,
                                          typesetter: true,
                                        );
                                        onFileUpdated(updated);
                                        if (ctx.mounted) Navigator.of(ctx).pop();
                                      } catch (e) {
                                        setModalState(() {
                                          saving = false;
                                          err = e.toString();
                                        });
                                      }
                                    },
                              icon: const Icon(Icons.undo_rounded, size: 16),
                              label: Text(isZh ? '撤回嵌字' : 'Undo TS'),
                            ),
                          if (project.withAuthor && file.originalAuthor.isNotEmpty)
                            OutlinedButton.icon(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      setModalState(() => saving = true);
                                      try {
                                        final updated = await ctrl.api.undoFileCompletion(
                                          fileId: file.id,
                                          originalAuthor: true,
                                        );
                                        onFileUpdated(updated);
                                        if (ctx.mounted) Navigator.of(ctx).pop();
                                      } catch (e) {
                                        setModalState(() {
                                          saving = false;
                                          err = e.toString();
                                        });
                                      }
                                    },
                              icon: const Icon(Icons.undo_rounded, size: 16),
                              label: Text(isZh ? '撤回原作者' : 'Undo Author'),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),
                    MoeflowGradientButton(
                      label: isZh ? '保存负责人署名' : 'Save Credits',
                      icon: Icons.save_outlined,
                      isLoading: saving,
                      expanded: true,
                      onPressed: () async {
                        setModalState(() {
                          saving = true;
                          err = null;
                        });
                        try {
                          MoeflowFile latest = file;
                          // Branch 4: non-empty role assignees
                          final nextTl = tlCtrl.text.trim();
                          final nextPr = prCtrl.text.trim();
                          final nextTs = tsCtrl.text.trim();
                          final rolePayloadChanged =
                              (canEditTlPr && nextTl != file.translator && nextTl.isNotEmpty) ||
                              (canEditTlPr &&
                                  project.withProofread &&
                                  nextPr != file.proofreader &&
                                  nextPr.isNotEmpty) ||
                              (canEditTs && nextTs != file.typesetter && nextTs.isNotEmpty);

                          if (rolePayloadChanged) {
                            latest = await ctrl.api.updateFileRoles(
                              fileId: file.id,
                              translator:
                                  canEditTlPr && nextTl != file.translator ? nextTl : null,
                              replaceTranslator: true,
                              proofreader: canEditTlPr &&
                                      project.withProofread &&
                                      nextPr != file.proofreader
                                  ? nextPr
                                  : null,
                              typesetter: canEditTs && nextTs != file.typesetter ? nextTs : null,
                            );
                          }

                          // Branch 1 (mutually exclusive!): original_author
                          if (canEditAu &&
                              project.withAuthor &&
                              auCtrl.text.trim() != file.originalAuthor) {
                            latest = await ctrl.api.updateFileOriginalAuthor(
                              fileId: file.id,
                              originalAuthor: auCtrl.text.trim(),
                            );
                          }

                          onFileUpdated(latest);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        } catch (e) {
                          setModalState(() {
                            saving = false;
                            err = e.toString();
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showRenameDialog(BuildContext context) async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    final nameCtrl = TextEditingController(text: file.name);
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        var saving = false;
        String? err;
        return StatefulBuilder(
          builder: (ctx, setModalState) => AlertDialog(
            title: Text(isZh ? '重命名页稿' : 'Rename File'),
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
                    labelText: isZh ? '新文件名（保持相同扩展名）' : 'New Filename (keep extension)',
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
                          await ctrl.api.renameFile(fileId: file.id, newName: nameCtrl.text);
                          onFileUpdated(file.copyWith(name: nameCtrl.text.trim()));
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        } catch (e) {
                          setModalState(() {
                            saving = false;
                            err = e.toString();
                          });
                        }
                      },
                child: Text(isZh ? '确定' : 'Rename'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isZh ? '删除页稿？' : 'Delete Page?'),
        content: Text(
          isZh
              ? '确定删除「${file.name}」及其全部标号与译文？此操作不可恢复。'
              : 'Delete "${file.name}" and all its markers and translations?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isZh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isZh ? '删除' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      try {
        await ctrl.api.deleteFile(file.id);
        onFileDeleted();
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;
    final isAdmin = ctrl.currentUser?.admin == true;

    final canEditAnyRole = project.canEditTranslatorOrProofreader(isSiteAdmin: isAdmin) ||
        project.canEditTypesetter(isSiteAdmin: isAdmin) ||
        (ctrl.isIrohaMod && project.canEditOriginalAuthor(isSiteAdmin: isAdmin));

    final resolvedCover =
        (!file.isGeneratingCover && file.coverUrl.isNotEmpty) ? ctrl.api.resolveUrl(file.coverUrl) : '';

    if (gridMode) {
      return _buildDesktopGridCard(
        context: context,
        ctrl: ctrl,
        tokens: tokens,
        isZh: isZh,
        isAdmin: isAdmin,
        canEditAnyRole: canEditAnyRole,
        resolvedCover: resolvedCover,
      );
    }

    return MoeflowPrismCard(
      isTypesetCompleted: file.isTypesetCompleted,
      onTap: file.availableInProject && !file.isBlocked && !file.isWaitingUpload
          ? onOpenEditor
          : null,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Thumbnail Preview
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 82,
                  height: 106,
                  color: tokens.elevated,
                  child: file.isBlocked
                      ? Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.block_rounded, color: tokens.errorColor, size: 24),
                            const SizedBox(height: 4),
                            Text(
                              isZh ? '已屏蔽' : 'Blocked',
                              style: TextStyle(color: tokens.errorColor, fontSize: 10.5),
                            ),
                          ],
                        )
                      : file.isWaitingUpload
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.cloud_upload_outlined, color: tokens.warningColor, size: 24),
                                const SizedBox(height: 4),
                                Text(
                                  isZh ? '待传图' : 'Pending',
                                  style: TextStyle(color: tokens.warningColor, fontSize: 10.5),
                                ),
                              ],
                            )
                          : file.isGeneratingCover || resolvedCover.isEmpty
                              ? Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.hourglass_top_rounded,
                                      color: tokens.textMuted,
                                      size: 22,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      isZh ? '缩略图中' : 'Thumb…',
                                      style: TextStyle(color: tokens.textMuted, fontSize: 10.5),
                                    ),
                                  ],
                                )
                              : CachedNetworkImage(
                                  cacheManager: MoeflowImageCacheManager.instance,
                                  imageUrl: resolvedCover,
                                  fit: BoxFit.cover,
                                  placeholder: (_, _) => const Center(
                                    child: SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                  ),
                                  errorWidget: (_, _, _) =>
                                      Icon(Icons.broken_image_outlined, color: tokens.textMuted),
                                ),
                ),
              ),
              const SizedBox(width: 12),

              // Title, Status Badges & Progress
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            file.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        PopupMenuButton<String>(
                          icon: Icon(Icons.more_vert_rounded, size: 19, color: tokens.textSecondary),
                          onSelected: (action) {
                            switch (action) {
                              case 'roles':
                                _showRoleAndUndoSheet(context);
                              case 'rename':
                                _showRenameDialog(context);
                              case 'delete':
                                _confirmDelete(context);
                            }
                          },
                          itemBuilder: (_) => [
                            if (canEditAnyRole)
                              PopupMenuItem(
                                value: 'roles',
                                child: Text(isZh ? '编辑署名 / 撤回完成' : 'Edit Credits / Undo'),
                              ),
                            if (ctrl.isIrohaMod &&
                                project.isWorking &&
                                project.can(MoeflowPermissions.renameFile, isSiteAdmin: isAdmin))
                              PopupMenuItem(
                                value: 'rename',
                                child: Text(isZh ? '重命名页稿' : 'Rename'),
                              ),
                            if (project.isWorking &&
                                project.can(MoeflowPermissions.deleteFile, isSiteAdmin: isAdmin))
                              PopupMenuItem(
                                value: 'delete',
                                child: Text(
                                  isZh ? '删除页稿' : 'Delete',
                                  style: TextStyle(color: tokens.errorColor),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _CountBadge(
                          label: isZh ? '译' : 'TL',
                          done: file.effectiveTranslatedCount,
                          total: file.sourceCount,
                          accent: tokens.primaryAccent,
                        ),
                        if (project.withProofread)
                          _CountBadge(
                            label: isZh ? '校' : 'PR',
                            done: file.effectiveCheckedCount,
                            total: file.sourceCount,
                            accent: tokens.focusRing,
                          ),
                        if (file.isTypesetCompleted)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: tokens.successColor.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isZh ? '已嵌字 ✓' : 'Typeset ✓',
                              style: TextStyle(
                                color: tokens.successColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (file.isPendingReview)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: tokens.warningColor.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isZh ? '待审核' : 'Pending Review',
                              style: TextStyle(
                                color: tokens.warningColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    RoleAttributionList(
                      translator: file.translator,
                      proofreader: file.proofreader,
                      typesetter: file.typesetter,
                      originalAuthor: file.originalAuthor,
                      withProofread: project.withProofread,
                      withAuthor: project.withAuthor,
                      localeCode: ctrl.localeCode,
                      onEditTap: canEditAnyRole ? () => _showRoleAndUndoSheet(context) : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Visual card mirroring original MoeFlow web `FileItem.tsx` for PC / Landscape grids.
  Widget _buildDesktopGridCard({
    required BuildContext context,
    required MoeflowAppController ctrl,
    required MoeflowThemeTokens tokens,
    required bool isZh,
    required bool isAdmin,
    required bool canEditAnyRole,
    required String resolvedCover,
  }) {
    final canOpen = file.availableInProject && !file.isBlocked && !file.isWaitingUpload;

    Widget coverWidget;
    if (file.isBlocked) {
      coverWidget = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.block_rounded, color: tokens.errorColor, size: 28),
          const SizedBox(height: 4),
          Text(isZh ? '图片已屏蔽' : 'Blocked', style: TextStyle(color: tokens.errorColor, fontSize: 12)),
        ],
      );
    } else if (file.isWaitingUpload) {
      coverWidget = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.cloud_upload_outlined, color: tokens.warningColor, size: 28),
          const SizedBox(height: 4),
          Text(
            isZh ? '待上传同名图片' : 'Waiting upload',
            style: TextStyle(color: tokens.warningColor, fontSize: 11.5),
          ),
        ],
      );
    } else if (file.isGeneratingCover || resolvedCover.isEmpty) {
      coverWidget = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.hourglass_top_rounded, color: tokens.textMuted, size: 26),
          const SizedBox(height: 4),
          Text(
            isZh ? '缩略图生成中…' : 'Generating thumb…',
            style: TextStyle(color: tokens.textMuted, fontSize: 11.5),
          ),
        ],
      );
    } else {
      coverWidget = CachedNetworkImage(
        cacheManager: MoeflowImageCacheManager.instance,
        imageUrl: resolvedCover,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        placeholder: (_, _) => const Center(
          child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        ),
        errorWidget: (_, _, _) => Icon(Icons.broken_image_outlined, color: tokens.textMuted),
      );
    }

    return MoeflowPrismCard(
      isTypesetCompleted: file.isTypesetCompleted,
      isSelected: isSelected,
      onTap: canOpen ? onOpenEditor : null,
      padding: EdgeInsets.zero,
      borderRadius: 12,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Cover Preview with corner Select Checkbox + Quick Actions Menu
          SizedBox(
            height: 162,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: tokens.elevated, child: coverWidget),
                if (onToggleSelect != null)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.42),
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => onToggleSelect!(!isSelected),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            isSelected
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded,
                            size: 20,
                            color: isSelected ? tokens.focusRing : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.42),
                    borderRadius: BorderRadius.circular(8),
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.more_horiz_rounded, size: 20, color: Colors.white),
                      onSelected: (action) {
                        switch (action) {
                          case 'roles':
                            _showRoleAndUndoSheet(context);
                          case 'rename':
                            _showRenameDialog(context);
                          case 'delete':
                            _confirmDelete(context);
                        }
                      },
                      itemBuilder: (_) => [
                        if (canEditAnyRole)
                          PopupMenuItem(
                            value: 'roles',
                            child: Text(isZh ? '编辑署名 / 撤回完成' : 'Edit Credits / Undo'),
                          ),
                        if (project.isWorking &&
                            project.can(MoeflowPermissions.renameFile, isSiteAdmin: isAdmin))
                          PopupMenuItem(
                            value: 'rename',
                            child: Text(isZh ? '重命名页稿' : 'Rename'),
                          ),
                        if (project.isWorking &&
                            project.can(MoeflowPermissions.deleteFile, isSiteAdmin: isAdmin))
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(
                              isZh ? '删除页稿' : 'Delete',
                              style: TextStyle(color: tokens.errorColor),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (file.isTypesetCompleted || file.isPendingReview)
                  Positioned(
                    left: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: (file.isTypesetCompleted ? tokens.successColor : tokens.warningColor)
                            .withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        file.isTypesetCompleted
                            ? (isZh ? '已嵌字 ✓' : 'Typeset ✓')
                            : (isZh ? '待审核' : 'Pending'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Bottom Filename, Progress Counters & Compact Role Rows
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _CountBadge(
                              label: isZh ? '译' : 'TL',
                              done: file.effectiveTranslatedCount,
                              total: file.sourceCount,
                              accent: tokens.primaryAccent,
                            ),
                            if (project.withProofread)
                              _CountBadge(
                                label: isZh ? '校' : 'PR',
                                done: file.effectiveCheckedCount,
                                total: file.sourceCount,
                                accent: tokens.focusRing,
                              ),
                          ],
                        ),
                      ),
                      if (canEditAnyRole)
                        InkWell(
                          onTap: () => _showRoleAndUndoSheet(context),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Icon(Icons.edit_outlined, size: 15, color: tokens.textSecondary),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _CompactGridRoleLine(
                          label: isZh ? '翻译' : 'TL',
                          value: file.translator,
                          accent: tokens.primaryAccent,
                        ),
                        if (project.withProofread)
                          _CompactGridRoleLine(
                            label: isZh ? '校对' : 'PR',
                            value: file.proofreader,
                            accent: tokens.focusRing,
                          ),
                        _CompactGridRoleLine(
                          label: isZh ? '嵌字' : 'TS',
                          value: file.typesetter,
                          accent: tokens.successColor,
                        ),
                        if (project.withAuthor)
                          _CompactGridRoleLine(
                            label: isZh ? '原作' : 'AU',
                            value: file.originalAuthor,
                            accent: tokens.authorMarkerColor,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactGridRoleLine extends StatelessWidget {
  const _CompactGridRoleLine({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    final trimmed = value.trim();
    return Row(
      children: [
        Container(
          width: 32,
          padding: const EdgeInsets.symmetric(vertical: 1),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: accent,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            trimmed.isEmpty ? '—' : trimmed,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: trimmed.isEmpty ? tokens.textMuted : tokens.textPrimary,
              fontSize: 11.5,
            ),
          ),
        ),
      ],
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({
    required this.label,
    required this.done,
    required this.total,
    required this.accent,
  });

  final String label;
  final int done;
  final int total;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$label $done/$total',
        style: TextStyle(
          color: tokens.textPrimary,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
