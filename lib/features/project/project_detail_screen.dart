import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:path/path.dart' as p;

import '../../core/models/moeflow_models.dart';
import '../../core/network/moeflow_api_exception.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../shared/widgets/moeflow_chrome.dart';
import '../../shared/widgets/workspace_tab_visibility.dart';
import '../editor/manga_editor_screen.dart';
import 'ai_translate_sheet.dart';
import 'export_drawer_sheet.dart';
import 'file_card_widget.dart';
import 'social_import_sheet.dart';

class ProjectDetailScreen extends StatelessWidget {
  const ProjectDetailScreen({
    super.key,
    required this.projectId,
    this.initialProject,
    this.initialHighlightFileName,
  });

  final String projectId;
  final MoeflowProject? initialProject;
  final String? initialHighlightFileName;

  @override
  Widget build(BuildContext context) {
    return ProjectFilesPane(
      projectId: projectId,
      initialProject: initialProject,
      initialHighlightFileName: initialHighlightFileName,
      embeddedInDesktopWorkspace: false,
    );
  }
}

/// Reusable project files & toolbar workspace used both standalone in
/// [ProjectDetailScreen] (portrait/search) and inline on the PC desktop split pane.
class ProjectFilesPane extends StatefulWidget {
  const ProjectFilesPane({
    super.key,
    required this.projectId,
    this.initialProject,
    this.initialHighlightFileName,
    this.embeddedInDesktopWorkspace = false,
    this.onProjectMutated,
  });

  final String projectId;
  final MoeflowProject? initialProject;
  final String? initialHighlightFileName;
  final bool embeddedInDesktopWorkspace;
  final VoidCallback? onProjectMutated;

  @override
  State<ProjectFilesPane> createState() => _ProjectFilesPaneState();
}

class _ProjectFilesPaneState extends State<ProjectFilesPane> {
  late final TextEditingController _fileSearchCtrl;
  MoeflowProject? _project;
  List<MoeflowTarget> _targets = const [];
  MoeflowTarget? _selectedTarget;
  List<MoeflowFile> _files = const [];
  final Set<String> _selectedFileIds = <String>{};

  int _loadEpoch = 0;
  bool _loading = true;
  bool _uploading = false;
  bool _isDraggingFilesOver = false;
  int _uploadDone = 0;
  int _uploadTotal = 0;
  String _uploadingFileName = '';
  double _currentFileProgress = 0.0;
  String? _error;

  static const Set<String> _imageExtensions = {
    'png',
    'jpg',
    'jpeg',
    'webp',
    'gif',
    'bmp',
    'avif',
  };

  bool _isImageFilename(String name) {
    final dotIdx = name.lastIndexOf('.');
    if (dotIdx < 0 || dotIdx == name.length - 1) return false;
    return _imageExtensions.contains(name.substring(dotIdx + 1).toLowerCase());
  }

  List<XFile> _collectDroppedImages(List<DropItem> items) {
    final collected = <XFile>[];
    void walk(DropItem item) {
      if (item is DropItemDirectory) {
        for (final child in item.children) {
          walk(child);
        }
      } else if (_isImageFilename(item.name) || _isImageFilename(item.path)) {
        collected.add(XFile(item.path, name: item.name));
      }
    }

    for (final item in items) {
      walk(item);
    }
    return collected;
  }

  @override
  void initState() {
    super.initState();
    _project = widget.initialProject;
    _fileSearchCtrl = TextEditingController(text: widget.initialHighlightFileName ?? '');
    HardwareKeyboard.instance.addHandler(_handleHardwarePasteKey);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadProjectAndFiles());
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwarePasteKey);
    _fileSearchCtrl.dispose();
    super.dispose();
  }

  bool _isPaneVisible() {
    if (!mounted) return false;
    if (!WorkspaceTabVisibility.readIsTabVisible(context)) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    var hidden = false;
    context.visitAncestorElements((ancestor) {
      final w = ancestor.widget;
      if (w is Offstage && w.offstage) {
        hidden = true;
        return false;
      }
      return true;
    });
    return !hidden;
  }

  bool _isEditableTextFocused() {
    final focusCtx = FocusManager.instance.primaryFocus?.context;
    if (focusCtx == null) return false;
    if (focusCtx.widget is EditableText) return true;
    var inEditable = false;
    focusCtx.visitAncestorElements((ancestor) {
      if (ancestor.widget is EditableText) {
        inEditable = true;
        return false;
      }
      return true;
    });
    return inEditable;
  }

  bool _handleHardwarePasteKey(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.keyV) return false;
    final kb = HardwareKeyboard.instance;
    final hasPasteModifier = kIsWeb
        ? (kb.isControlPressed || kb.isMetaPressed)
        : (Platform.isMacOS ? kb.isMetaPressed : kb.isControlPressed);
    if (!hasPasteModifier || kb.isAltPressed || kb.isShiftPressed) return false;

    final size = MediaQuery.sizeOf(context);
    final isWideLandscape =
        widget.embeddedInDesktopWorkspace || (size.width >= 760 && size.width > size.height);
    if (!isWideLandscape) return false;
    if (!_isPaneVisible() || _isEditableTextFocused() || _uploading) return false;

    final proj = _project;
    final ctrl = MoeflowScope.read(context);
    final isAdmin = ctrl.currentUser?.admin == true;
    final canUpload =
        proj != null && proj.isWorking && proj.can(MoeflowPermissions.addFile, isSiteAdmin: isAdmin);
    if (!canUpload) return false;

    unawaited(_pasteImagesFromClipboard());
    return true;
  }

  String _detectClipboardImageExtension(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'png';
    }
    if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return 'jpg';
    }
    if (bytes.length >= 4 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return 'gif';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'webp';
    }
    if (bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return 'bmp';
    }
    return 'png';
  }

  Future<void> _pasteImagesFromClipboard({bool showEmptyHint = false}) async {
    final proj = _project;
    if (proj == null || _uploading || !mounted) return;
    final ctrl = MoeflowScope.read(context);
    final isAdmin = ctrl.currentUser?.admin == true;
    final isZh = ctrl.isZh;
    if (!proj.isWorking || !proj.can(MoeflowPermissions.addFile, isSiteAdmin: isAdmin)) {
      return;
    }

    final targetProjectId = widget.projectId;
    try {
      final filePaths = await Pasteboard.files();
      final imageFiles = <XFile>[
        for (final filePath in filePaths)
          if (_isImageFilename(filePath) && File(filePath).existsSync())
            XFile(filePath, name: p.basename(filePath)),
      ];
      if (imageFiles.isNotEmpty) {
        await _uploadImageBatch(imageFiles, targetProjectId: targetProjectId);
        return;
      }

      final bytes = await Pasteboard.image;
      if (bytes != null && bytes.isNotEmpty) {
        final now = DateTime.now();
        String two(int n) => n.toString().padLeft(2, '0');
        final ext = _detectClipboardImageExtension(bytes);
        final stamp =
            '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}';
        final fileName = 'paste_$stamp.$ext';
        await _uploadPayloadBatch(
          [
            (name: fileName, readBytes: () async => bytes),
          ],
          targetProjectId: targetProjectId,
        );
        return;
      }

      if (showEmptyHint && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isZh ? '剪贴板中未检测到图片' : 'No image found in clipboard.',
            ),
          ),
        );
      }
    } catch (e) {
      if (showEmptyHint && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  @override
  void didUpdateWidget(covariant ProjectFilesPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.projectId != oldWidget.projectId) {
      _loadEpoch++;
      _selectedFileIds.clear();
      _fileSearchCtrl.text = widget.initialHighlightFileName ?? '';
      setState(() {
        _project = widget.initialProject;
        _targets = const [];
        _selectedTarget = null;
        _files = const [];
        _isDraggingFilesOver = false;
        _uploading = false;
        _uploadDone = 0;
        _uploadTotal = 0;
        _uploadingFileName = '';
        _currentFileProgress = 0.0;
        _loading = true;
        _error = null;
      });
      _loadProjectAndFiles();
    } else if (widget.initialProject != null &&
        widget.initialProject != oldWidget.initialProject &&
        _project?.id == widget.projectId) {
      _project = widget.initialProject;
    }
  }

  Future<void> _loadProjectAndFiles() async {
    if (!mounted) return;
    final epoch = ++_loadEpoch;
    final requestedProjectId = widget.projectId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ctrl = MoeflowScope.read(context);
      final projFut = ctrl.api.getProject(requestedProjectId);
      final targetsFut = ctrl.api.getProjectTargets(requestedProjectId);
      final results = await Future.wait([projFut, targetsFut]);
      if (!mounted || epoch != _loadEpoch) return;

      final proj = results[0] as MoeflowProject;
      final targets = results[1] as List<MoeflowTarget>;
      final chosenTarget = _selectedTarget != null
          ? targets.where((t) => t.id == _selectedTarget!.id).firstOrNull ?? targets.firstOrNull
          : targets.firstOrNull;

      var files = <MoeflowFile>[];
      if (chosenTarget != null) {
        final filePage = await ctrl.api.getProjectFiles(
          projectId: proj.id,
          targetId: chosenTarget.id,
          word: _fileSearchCtrl.text,
          limit: 100,
        );
        files = filePage.items;
      }

      if (!mounted || epoch != _loadEpoch) return;
      setState(() {
        _project = proj;
        _targets = targets;
        _selectedTarget = chosenTarget;
        _files = files;
        _selectedFileIds.removeWhere((id) => !files.any((f) => f.id == id));
      });
    } catch (e) {
      if (!mounted || epoch != _loadEpoch) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted && epoch == _loadEpoch) setState(() => _loading = false);
    }
  }

  Future<void> _reloadFilesOnly() async {
    final proj = _project;
    final target = _selectedTarget;
    if (proj == null || target == null) return;
    final epoch = ++_loadEpoch;
    setState(() => _loading = true);
    try {
      final ctrl = MoeflowScope.read(context);
      final page = await ctrl.api.getProjectFiles(
        projectId: proj.id,
        targetId: target.id,
        word: _fileSearchCtrl.text,
        limit: 100,
      );
      if (!mounted || epoch != _loadEpoch) return;
      setState(() {
        _files = page.items;
        _selectedFileIds.removeWhere((id) => !_files.any((f) => f.id == id));
      });
    } catch (e) {
      if (!mounted || epoch != _loadEpoch) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted && epoch == _loadEpoch) setState(() => _loading = false);
    }
  }

  Future<void> _pickAndUploadImages() async {
    final targetProjectId = widget.projectId;
    final picker = ImagePicker();
    final picked = await picker.pickMultiImage();
    await _uploadImageBatch(picked, targetProjectId: targetProjectId);
  }

  Future<void> _handleDroppedFiles(DropDoneDetails details) async {
    if (!mounted || !_isPaneVisible()) return;
    final proj = _project;
    if (proj == null) return;
    final targetProjectId = widget.projectId;
    final ctrl = MoeflowScope.read(context);
    final isAdmin = ctrl.currentUser?.admin == true;
    final isZh = ctrl.isZh;
    if (!proj.isWorking || !proj.can(MoeflowPermissions.addFile, isSiteAdmin: isAdmin)) {
      return;
    }

    final droppedImages = _collectDroppedImages(details.files);
    if (droppedImages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh
                ? '未检测到支持的漫画图片格式（PNG / JPG / WEBP / GIF）'
                : 'No supported image files found (PNG / JPG / WEBP / GIF).',
          ),
        ),
      );
      return;
    }
    await _uploadImageBatch(droppedImages, targetProjectId: targetProjectId);
  }

  Future<void> _uploadImageBatch(
    List<XFile> batch, {
    String? targetProjectId,
  }) async {
    if (batch.isEmpty) return;
    await _uploadPayloadBatch(
      [
        for (final xf in batch)
          (
            name: xf.name.trim().isNotEmpty ? xf.name.trim() : p.basename(xf.path),
            readBytes: xf.readAsBytes,
          ),
      ],
      targetProjectId: targetProjectId,
    );
  }

  Future<void> _uploadPayloadBatch(
    List<({String name, Future<Uint8List> Function() readBytes})> batch, {
    String? targetProjectId,
  }) async {
    final proj = _project;
    if (proj == null || batch.isEmpty || !mounted) return;
    final effectiveProjectId = targetProjectId ?? widget.projectId;
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;

    setState(() {
      _uploading = true;
      _uploadDone = 0;
      _uploadTotal = batch.length;
      _uploadingFileName = batch.first.name;
      _currentFileProgress = 0.0;
    });

    final dupMessages = <String>[];
    final errors = <String>[];

    for (final item in batch) {
      if (!mounted) break;
      if (widget.projectId == effectiveProjectId) {
        setState(() {
          _uploadingFileName = item.name;
          _currentFileProgress = 0.0;
        });
      }
      try {
        final bytes = await item.readBytes();
        if (bytes.isEmpty) continue;
        await ctrl.api.uploadProjectImage(
          projectId: effectiveProjectId,
          fileName: item.name,
          bytes: bytes,
          onSendProgress: (sent, total) {
            if (!mounted || widget.projectId != effectiveProjectId || total <= 0) return;
            final next = (sent / total).clamp(0.0, 1.0);
            if ((next - _currentFileProgress).abs() >= 0.02 || next >= 1.0) {
              setState(() => _currentFileProgress = next);
            }
          },
        );
      } on MoeflowApiException catch (e) {
        if (e.isDuplicateFile) {
          dupMessages.add('${item.name}: ${e.message}');
        } else {
          errors.add('${item.name}: ${e.message}');
        }
      } catch (e) {
        errors.add('${item.name}: $e');
      } finally {
        if (mounted && widget.projectId == effectiveProjectId) {
          setState(() {
            _uploadDone++;
            _currentFileProgress = 0.0;
          });
        }
      }
    }

    if (!mounted) return;
    if (widget.projectId == effectiveProjectId) {
      setState(() {
        _uploading = false;
        _uploadingFileName = '';
        _currentFileProgress = 0.0;
      });
      await _loadProjectAndFiles();
    }
    widget.onProjectMutated?.call();

    if (!mounted) return;
    if (dupMessages.isNotEmpty || errors.isNotEmpty) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(isZh ? '上传结果提示' : 'Upload Summary'),
          content: SingleChildScrollView(
            child: Text([
              if (dupMessages.isNotEmpty) ...[
                isZh ? '【团队级 MD5 重复提醒】' : '[Team MD5 Duplicates]',
                ...dupMessages,
              ],
              if (errors.isNotEmpty) ...[
                isZh ? '【上传失败】' : '[Errors]',
                ...errors,
              ],
            ].join('\n')),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(isZh ? '知道了' : 'OK'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _showProjectSettingsSheet() async {
    final proj = _project;
    if (proj == null) return;
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ProjectSettingsAndAuthorTemplateSheet(project: proj),
    );
    if (updated == true && mounted) {
      await _loadProjectAndFiles();
      widget.onProjectMutated?.call();
    }
  }

  Future<void> _openEditor(MoeflowFile file) async {
    final proj = _project;
    final target = _selectedTarget;
    if (proj == null || target == null) return;
    final imageFiles =
        _files.where((f) => f.isImage && f.availableInProject && !f.isBlocked && !f.isWaitingUpload).toList();

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MangaEditorScreen(
          project: proj,
          target: target,
          initialFile: file,
          projectImages: imageFiles.isNotEmpty ? imageFiles : [file],
        ),
      ),
    );
    if (mounted) {
      await _loadProjectAndFiles();
      widget.onProjectMutated?.call();
    }
  }

  Widget _buildUploadProgressBanner(MoeflowThemeTokens tokens, bool isZh) {
    final total = _uploadTotal > 0 ? _uploadTotal : 1;
    final currentIdx = (_uploadDone + 1).clamp(1, total);
    final overall = ((_uploadDone + _currentFileProgress) / total).clamp(0.0, 1.0);
    final pct = (overall * 100).round();

    return Container(
      key: const Key('upload_progress_banner'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: tokens.componentSelected,
        border: Border(bottom: BorderSide(color: tokens.focusRing, width: 1.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_upload_outlined, size: 17, color: tokens.primaryAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isZh
                      ? '正在上传 ($currentIdx/$total)${_uploadingFileName.isNotEmpty ? ' · $_uploadingFileName' : ''}'
                      : 'Uploading ($currentIdx/$total)${_uploadingFileName.isNotEmpty ? ' · $_uploadingFileName' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$pct%',
                key: const Key('upload_progress_percent'),
                style: TextStyle(
                  color: tokens.primaryAccent,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              key: const Key('upload_progress_bar'),
              value: overall,
              minHeight: 7,
            ),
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
    final isAdmin = ctrl.currentUser?.admin == true;
    final proj = _project;
    final target = _selectedTarget;

    final screenSize = MediaQuery.sizeOf(context);
    final isWideLandscape = widget.embeddedInDesktopWorkspace ||
        (screenSize.width >= 760 && screenSize.width > screenSize.height);
    final selectedFiles = _selectedFileIds.isEmpty
        ? _files.where((f) => f.isImage && !f.isBlocked).toList()
        : _files.where((f) => _selectedFileIds.contains(f.id) && f.isImage && !f.isBlocked).toList();

    Future<void> openAiTranslate() async {
      if (target == null || selectedFiles.isEmpty) return;
      final changed = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => AiTranslateSheet(
          files: selectedFiles,
          target: target,
        ),
      );
      if (changed == true && mounted) {
        await _loadProjectAndFiles();
        widget.onProjectMutated?.call();
      }
    }

    Future<void> openExport() async {
      if (proj == null || target == null) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => ExportDrawerSheet(
          project: proj,
          target: target,
          selectedFileIds: _selectedFileIds.isNotEmpty ? _selectedFileIds.toList() : null,
        ),
      );
      if (mounted) _loadProjectAndFiles();
    }

    Future<void> openSocialImport() async {
      if (proj == null) return;
      final refreshed = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => SocialImportSheet(projectId: proj.id),
      );
      if (refreshed == true && mounted) {
        await _loadProjectAndFiles();
        widget.onProjectMutated?.call();
      }
    }

    final bodyContent = _error != null && proj == null
        ? MoeflowEmptyOrErrorView(
            icon: Icons.error_outline_rounded,
            title: isZh ? '无法打开项目' : 'Could not load project',
            message: _error,
            actionLabel: isZh ? '重试' : 'Retry',
            onAction: _loadProjectAndFiles,
            isError: true,
          )
        : Column(
            children: [
              if (_uploading)
                LinearProgressIndicator(
                  value: _uploadTotal > 0 ? _uploadDone / _uploadTotal : null,
                ),

              // Embedded Desktop Header Strip (when displayed inline inside MyProjects / Teams)
              if (widget.embeddedInDesktopWorkspace && proj != null)
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 16, 10),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    border: Border(bottom: BorderSide(color: tokens.border)),
                  ),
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
                                    proj.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: tokens.textPrimary,
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                ProjectModeBadge(
                                  withProofread: proj.withProofread,
                                  withAuthor: proj.withAuthor,
                                  localeCode: ctrl.localeCode,
                                  compact: true,
                                ),
                                if (proj.isArchived) ...[
                                  const SizedBox(width: 6),
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(
                                      isZh ? '已归档（只读）' : 'Archived',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (proj.intro.trim().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                proj.intro,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: tokens.textMuted, fontSize: 12),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: isZh ? '刷新页稿' : 'Refresh',
                        onPressed: _loadProjectAndFiles,
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                      ),
                      IconButton(
                        tooltip: isZh ? '项目设置与作者模板' : 'Project Settings',
                        onPressed: _showProjectSettingsSheet,
                        icon: const Icon(Icons.tune_rounded, size: 20),
                      ),
                    ],
                  ),
                ),

              // Project Toolbar (PC / Landscape inline web toolbar vs Portrait compact stack)
              if (proj != null)
                isWideLandscape
                    ? Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                        decoration: BoxDecoration(
                          color: tokens.surface,
                          border: Border(bottom: BorderSide(color: tokens.border)),
                        ),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (!widget.embeddedInDesktopWorkspace)
                              ProjectModeBadge(
                                withProofread: proj.withProofread,
                                withAuthor: proj.withAuthor,
                                localeCode: ctrl.localeCode,
                              ),
                            if (!widget.embeddedInDesktopWorkspace && proj.isArchived)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  isZh ? '已归档（只读）' : 'Archived',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                            if (_targets.isNotEmpty)
                              DropdownButton<String>(
                                value: target?.id,
                                underline: const SizedBox.shrink(),
                                items: [
                                  for (final t in _targets)
                                    DropdownMenuItem(
                                      value: t.id,
                                      child: Text(
                                        '→ ${t.language.displayName(isZh)}',
                                        style: TextStyle(
                                          color: tokens.textPrimary,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                ],
                                onChanged: (nextId) {
                                  final next =
                                      _targets.where((t) => t.id == nextId).firstOrNull;
                                  if (next != null && next.id != target?.id) {
                                    setState(() => _selectedTarget = next);
                                    _reloadFilesOnly();
                                  }
                                },
                              ),
                            SizedBox(
                              width: 210,
                              child: TextField(
                                controller: _fileSearchCtrl,
                                decoration: InputDecoration(
                                  hintText: isZh ? '筛选页稿文件名…' : 'Filter filename…',
                                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                                  isDense: true,
                                  suffixIcon: _fileSearchCtrl.text.isNotEmpty
                                      ? IconButton(
                                          onPressed: () {
                                            _fileSearchCtrl.clear();
                                            _reloadFilesOnly();
                                          },
                                          icon: const Icon(Icons.clear_rounded, size: 16),
                                        )
                                      : null,
                                ),
                                onSubmitted: (_) => _reloadFilesOnly(),
                              ),
                            ),
                            if (_files.isNotEmpty)
                              TextButton.icon(
                                onPressed: () {
                                  setState(() {
                                    if (_selectedFileIds.length == _files.length) {
                                      _selectedFileIds.clear();
                                    } else {
                                      _selectedFileIds
                                        ..clear()
                                        ..addAll(_files.map((f) => f.id));
                                    }
                                  });
                                },
                                icon: Icon(
                                  _selectedFileIds.length == _files.length
                                      ? Icons.deselect_outlined
                                      : Icons.select_all_rounded,
                                  size: 17,
                                ),
                                label: Text(
                                  _selectedFileIds.isEmpty
                                      ? (isZh ? '全选 (${_files.length})' : 'Select All')
                                      : (isZh
                                          ? '已选 ${_selectedFileIds.length} 张'
                                          : '${_selectedFileIds.length} selected'),
                                ),
                              ),
                            if (proj.isWorking &&
                                proj.can(MoeflowPermissions.addFile, isSiteAdmin: isAdmin)) ...[
                              MoeflowGradientButton(
                                label: _uploading
                                    ? '$_uploadDone/$_uploadTotal'
                                    : (isZh ? '上传页稿' : 'Upload'),
                                icon: Icons.upload_file_rounded,
                                compact: true,
                                onPressed: _uploading ? null : _pickAndUploadImages,
                              ),
                              OutlinedButton.icon(
                                key: const Key('paste_image_upload_btn'),
                                onPressed: _uploading
                                    ? null
                                    : () => _pasteImagesFromClipboard(showEmptyHint: true),
                                icon: const Icon(Icons.content_paste_go_rounded, size: 17),
                                label: Text(isZh ? '粘贴上传' : 'Paste (Ctrl+V)'),
                              ),
                              if (ctrl.isIrohaMod)
                                OutlinedButton.icon(
                                  onPressed: openSocialImport,
                                  icon: const Icon(Icons.add_link_rounded, size: 17),
                                  label: Text(isZh ? '社媒导入' : 'Import URL'),
                                ),
                            ],
                            if (target != null &&
                                proj.isWorking &&
                                _files.isNotEmpty &&
                                proj.can(MoeflowPermissions.addTra, isSiteAdmin: isAdmin))
                              OutlinedButton.icon(
                                onPressed: openAiTranslate,
                                icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                                label: Text(
                                  _selectedFileIds.isEmpty
                                      ? (isZh ? 'AI 机翻' : 'AI Translate')
                                      : (isZh
                                          ? 'AI 机翻 (${_selectedFileIds.length})'
                                          : 'AI (${_selectedFileIds.length})'),
                                ),
                              ),
                            if (target != null &&
                                proj.can(MoeflowPermissions.outputTra, isSiteAdmin: isAdmin))
                              OutlinedButton.icon(
                                onPressed: openExport,
                                icon: const Icon(Icons.archive_outlined, size: 17),
                                label: Text(
                                  _selectedFileIds.isEmpty
                                      ? (isZh ? '导出' : 'Export')
                                      : (isZh
                                          ? '导出 (${_selectedFileIds.length})'
                                          : 'Export (${_selectedFileIds.length})'),
                                ),
                              ),
                          ],
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                ProjectModeBadge(
                                  withProofread: proj.withProofread,
                                  withAuthor: proj.withAuthor,
                                  localeCode: ctrl.localeCode,
                                ),
                                const SizedBox(width: 8),
                                if (proj.isArchived)
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(
                                      isZh ? '已归档（只读）' : 'Archived (Read-only)',
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                  ),
                                const Spacer(),
                                if (_targets.isNotEmpty)
                                  DropdownButton<String>(
                                    value: target?.id,
                                    underline: const SizedBox.shrink(),
                                    items: [
                                      for (final t in _targets)
                                        DropdownMenuItem(
                                          value: t.id,
                                          child: Text(
                                            '→ ${t.language.displayName(isZh)}',
                                            style: TextStyle(
                                              color: tokens.textPrimary,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                        ),
                                    ],
                                    onChanged: (nextId) {
                                      final next =
                                          _targets.where((t) => t.id == nextId).firstOrNull;
                                      if (next != null && next.id != target?.id) {
                                        setState(() => _selectedTarget = next);
                                        _reloadFilesOnly();
                                      }
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _fileSearchCtrl,
                              decoration: InputDecoration(
                                hintText: isZh ? '按页稿文件名筛选…' : 'Filter pages by filename…',
                                prefixIcon: const Icon(Icons.search_rounded),
                                isDense: true,
                                suffixIcon: _fileSearchCtrl.text.isNotEmpty
                                    ? IconButton(
                                        onPressed: () {
                                          _fileSearchCtrl.clear();
                                          _reloadFilesOnly();
                                        },
                                        icon: const Icon(Icons.clear_rounded, size: 18),
                                      )
                                    : null,
                              ),
                              onSubmitted: (_) => _reloadFilesOnly(),
                            ),
                          ],
                        ),
                      ),

              if (_uploading) _buildUploadProgressBanner(tokens, isZh),

              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _files.isEmpty
                        ? MoeflowEmptyOrErrorView(
                            icon: Icons.collections_outlined,
                            title: isZh ? '暂无页稿' : 'No Manga Pages Yet',
                            message: isZh
                                ? (isWideLandscape
                                    ? '直接拖拽图片/文件夹到此区域、或按 Ctrl+V 粘贴剪贴板图片上传，也可点击「上传页稿 / 社媒导入」。'
                                    : '上传本地漫画页稿，或从 X / Bluesky / Pixiv 批量抓取导入。')
                                : (isWideLandscape
                                    ? 'Drag and drop images/folders here, press Ctrl+V to paste clipboard images, or click Upload / Import URL.'
                                    : 'Upload manga pages or import from X, Bluesky, or Pixiv.'),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadProjectAndFiles,
                            child: isWideLandscape
                                ? GridView.builder(
                                    padding: const EdgeInsets.all(20),
                                    gridDelegate:
                                        SliverGridDelegateWithMaxCrossAxisExtent(
                                      maxCrossAxisExtent: 232,
                                      mainAxisExtent: (proj!.withProofread && proj.withAuthor)
                                          ? 344
                                          : (proj.withProofread || proj.withAuthor)
                                              ? 324
                                              : 304,
                                      crossAxisSpacing: 14,
                                      mainAxisSpacing: 14,
                                    ),
                                    itemCount: _files.length,
                                    itemBuilder: (context, idx) {
                                      final f = _files[idx];
                                      return FileCardWidget(
                                        file: f,
                                        project: proj,
                                        gridMode: true,
                                        isSelected: _selectedFileIds.contains(f.id),
                                        onToggleSelect: (sel) {
                                          setState(() {
                                            if (sel) {
                                              _selectedFileIds.add(f.id);
                                            } else {
                                              _selectedFileIds.remove(f.id);
                                            }
                                          });
                                        },
                                        onOpenEditor: () => _openEditor(f),
                                        onFileUpdated: (updated) {
                                          setState(() {
                                            _files = [
                                              for (final item in _files)
                                                if (item.id == updated.id) updated else item,
                                            ];
                                          });
                                          widget.onProjectMutated?.call();
                                        },
                                        onFileDeleted: () {
                                          setState(() {
                                            _selectedFileIds.remove(f.id);
                                            _files =
                                                _files.where((item) => item.id != f.id).toList();
                                          });
                                          widget.onProjectMutated?.call();
                                        },
                                      );
                                    },
                                  )
                                : ListView.separated(
                                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                                    itemCount: _files.length,
                                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                                    itemBuilder: (context, idx) {
                                      final f = _files[idx];
                                      return FileCardWidget(
                                        file: f,
                                        project: proj!,
                                        onOpenEditor: () => _openEditor(f),
                                        onFileUpdated: (updated) {
                                          setState(() {
                                            _files = [
                                              for (final item in _files)
                                                if (item.id == updated.id) updated else item,
                                            ];
                                          });
                                        },
                                        onFileDeleted: () {
                                          setState(() {
                                            _files =
                                                _files.where((item) => item.id != f.id).toList();
                                          });
                                        },
                                      );
                                    },
                                  ),
                          ),
              ),
            ],
          );

    final canUploadHere =
        proj != null && proj.isWorking && proj.can(MoeflowPermissions.addFile, isSiteAdmin: isAdmin);
    final isPaneActive = WorkspaceTabVisibility.isTabVisibleOf(context) &&
        (ModalRoute.of(context)?.isCurrent ?? true);

    final wrappedDropContent = DropTarget(
      enable: canUploadHere && !_uploading && isPaneActive,
      onDragEntered: (_) {
        if (canUploadHere && _isPaneVisible() && !_isDraggingFilesOver) {
          setState(() => _isDraggingFilesOver = true);
        }
      },
      onDragExited: (_) {
        if (_isDraggingFilesOver) {
          setState(() => _isDraggingFilesOver = false);
        }
      },
      onDragDone: (details) {
        if (_isDraggingFilesOver) {
          setState(() => _isDraggingFilesOver = false);
        }
        if (!_isPaneVisible()) return;
        _handleDroppedFiles(details);
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          bodyContent,
          if (_isDraggingFilesOver && canUploadHere && isPaneActive)
            IgnorePointer(
              child: Container(
                margin: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: tokens.primaryAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: tokens.primaryAccent,
                    width: 2.5,
                  ),
                ),
                alignment: Alignment.center,
                child: Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: tokens.primaryAccent),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cloud_upload_outlined,
                          size: 44,
                          color: tokens.primaryAccent,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          isZh
                              ? '松开鼠标即可上传漫画页稿至「${proj.name}」'
                              : 'Drop images or folders to upload to "${proj.name}"',
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isZh
                              ? '支持 PNG / JPG / WEBP / GIF 批量拖入'
                              : 'Supports batch PNG / JPG / WEBP / GIF',
                          style: TextStyle(color: tokens.textSecondary, fontSize: 12.5),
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

    if (widget.embeddedInDesktopWorkspace) {
      return ColoredBox(
        color: tokens.canvas,
        child: wrappedDropContent,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(proj?.name ?? (isZh ? '项目详情' : 'Project')),
        actions: isWideLandscape
            ? [
                if (proj != null)
                  IconButton(
                    tooltip: isZh ? '刷新' : 'Refresh',
                    onPressed: _loadProjectAndFiles,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                if (proj != null)
                  IconButton(
                    tooltip: isZh ? '项目设置与作者模板' : 'Project Settings',
                    onPressed: _showProjectSettingsSheet,
                    icon: const Icon(Icons.tune_rounded),
                  ),
              ]
            : [
                if (proj != null &&
                    target != null &&
                    proj.isWorking &&
                    _files.isNotEmpty &&
                    proj.can(MoeflowPermissions.addTra, isSiteAdmin: isAdmin))
                  IconButton(
                    tooltip: isZh ? 'AI 批量机翻' : 'AI Batch Translate',
                    onPressed: openAiTranslate,
                    icon: const Icon(Icons.auto_awesome_rounded),
                  ),
                if (proj != null &&
                    target != null &&
                    proj.can(MoeflowPermissions.outputTra, isSiteAdmin: isAdmin))
                  IconButton(
                    tooltip: isZh ? '导出译制包' : 'Export',
                    onPressed: openExport,
                    icon: const Icon(Icons.archive_outlined),
                  ),
                if (proj != null)
                  IconButton(
                    tooltip: isZh ? '项目设置与作者模板' : 'Project Settings',
                    onPressed: _showProjectSettingsSheet,
                    icon: const Icon(Icons.tune_rounded),
                  ),
              ],
      ),
      floatingActionButton: !isWideLandscape &&
              proj != null &&
              proj.isWorking &&
              proj.can(MoeflowPermissions.addFile, isSiteAdmin: isAdmin)
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (ctrl.isIrohaMod) ...[
                  FloatingActionButton.small(
                    heroTag: 'social_import_fab',
                    tooltip: isZh ? '社媒/链接导入' : 'Import from X/Pixiv/URL',
                    onPressed: openSocialImport,
                    child: const Icon(Icons.add_link_rounded),
                  ),
                  const SizedBox(height: 10),
                ],
                FloatingActionButton.extended(
                  heroTag: 'upload_pages_fab',
                  onPressed: _uploading ? null : _pickAndUploadImages,
                  icon: const Icon(Icons.upload_file_rounded),
                  label: Text(
                    _uploading
                        ? '$_uploadDone/$_uploadTotal'
                        : (isZh ? '上传页稿' : 'Upload Pages'),
                  ),
                ),
              ],
            )
          : null,
      body: wrappedDropContent,
    );
  }
}

/// Project Settings & `author_label_template` Live Preview Sheet (`irohamod` feature).
class _ProjectSettingsAndAuthorTemplateSheet extends StatefulWidget {
  const _ProjectSettingsAndAuthorTemplateSheet({required this.project});

  final MoeflowProject project;

  @override
  State<_ProjectSettingsAndAuthorTemplateSheet> createState() =>
      _ProjectSettingsAndAuthorTemplateSheetState();
}

class _ProjectSettingsAndAuthorTemplateSheetState
    extends State<_ProjectSettingsAndAuthorTemplateSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _introCtrl;
  late final TextEditingController _templateCtrl;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.project.name);
    _introCtrl = TextEditingController(text: widget.project.intro);
    _templateCtrl = TextEditingController(text: widget.project.authorLabelTemplate);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _introCtrl.dispose();
    _templateCtrl.dispose();
    super.dispose();
  }

  void _insertToken(String token) {
    final text = _templateCtrl.text;
    final sel = _templateCtrl.selection;
    final start = sel.start >= 0 ? sel.start : text.length;
    final end = sel.end >= 0 ? sel.end : text.length;
    final updated = text.replaceRange(start, end, token);
    _templateCtrl.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + token.length),
    );
    setState(() {});
  }

  Future<void> _saveSettings() async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    if (ctrl.isIrohaMod && widget.project.withAuthor) {
      final invalid = AuthorTemplateHelper.findInvalidTokens(_templateCtrl.text);
      if (invalid.isNotEmpty) {
        setState(() {
          _error = isZh
              ? '不支持的占位符：${invalid.join(', ')}（仅限 {翻译}、{嵌字}、{原作者}）'
              : 'Unsupported placeholders: ${invalid.join(', ')}';
        });
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ctrl.api.updateProject(
        projectId: widget.project.id,
        name: _nameCtrl.text,
        intro: _introCtrl.text,
        authorLabelTemplate:
            (ctrl.isIrohaMod && widget.project.withAuthor) ? _templateCtrl.text : null,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;
    final isAdmin = ctrl.currentUser?.admin == true;
    final canChange = widget.project.can(MoeflowPermissions.changeGroup, isSiteAdmin: isAdmin);
    final canFinish = widget.project.can(MoeflowPermissions.finishProject, isSiteAdmin: isAdmin);

    final previewText = AuthorTemplateHelper.renderPreview(
      template: _templateCtrl.text,
      translator: '星野、白子',
      typesetter: '日奈',
      originalAuthor: '@blue_archive_jp',
    );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isZh ? '项目设置' : 'Project Settings',
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            if (_error != null) ...[
              Text(_error!, style: TextStyle(color: tokens.errorColor, fontSize: 13)),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _nameCtrl,
              enabled: canChange && widget.project.isWorking,
              decoration: InputDecoration(labelText: isZh ? '项目名称' : 'Project Name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _introCtrl,
              enabled: canChange && widget.project.isWorking,
              maxLines: 2,
              decoration: InputDecoration(labelText: isZh ? '项目简介' : 'Project Intro'),
            ),

            // Author Label Template Editor (irohamod when withAuthor == true)
            if (ctrl.isIrohaMod && widget.project.withAuthor) ...[
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isZh ? '作者信息模板（LabelPlus 第 3 组）' : 'Author Credit Template (Group 3)',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${_templateCtrl.text.length}/1000',
                    style: TextStyle(color: tokens.textMuted, fontSize: 11.5),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  for (final tok in const ['{翻译}', '{嵌字}', '{原作者}'])
                    ActionChip(
                      label: Text(tok, style: const TextStyle(fontSize: 12)),
                      onPressed: canChange && widget.project.isWorking
                          ? () => _insertToken(tok)
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _templateCtrl,
                enabled: canChange && widget.project.isWorking,
                maxLines: 4,
                maxLength: 1000,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: isZh
                      ? '例如：\n原作者：{原作者}\n翻译：{翻译}  嵌字：{嵌字}\nB站@BA校委会'
                      : 'e.g.\nArtist: {原作者}\nTL: {翻译}  TS: {嵌字}',
                ),
              ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: tokens.elevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tokens.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isZh ? '实时示例预览：' : 'Live Sample Preview:',
                      style: TextStyle(
                        color: tokens.authorMarkerColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      previewText.isNotEmpty ? previewText : '—',
                      style: TextStyle(color: tokens.textPrimary, fontSize: 12.5, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],

            if (canChange && widget.project.isWorking) ...[
              const SizedBox(height: 16),
              MoeflowGradientButton(
                label: isZh ? '保存项目设置' : 'Save Settings',
                icon: Icons.check_rounded,
                isLoading: _saving,
                expanded: true,
                onPressed: _saveSettings,
              ),
            ],

            // Lifecycle Actions (Archive / Unarchive / Finish / Resume)
            if (canFinish) ...[
              const SizedBox(height: 18),
              Divider(color: tokens.border),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (ctrl.isIrohaMod && widget.project.isWorking)
                    OutlinedButton.icon(
                      onPressed: _saving
                          ? null
                          : () async {
                              setState(() => _saving = true);
                              try {
                                await ctrl.api.archiveProject(widget.project.id);
                                if (context.mounted) Navigator.of(context).pop(true);
                              } catch (e) {
                                setState(() {
                                  _saving = false;
                                  _error = e.toString();
                                });
                              }
                            },
                      icon: const Icon(Icons.inventory_2_outlined, size: 17),
                      label: Text(isZh ? '归档项目（保留图片只读）' : 'Archive (Keep Images)'),
                    ),
                  if (ctrl.isIrohaMod && widget.project.isArchived)
                    OutlinedButton.icon(
                      onPressed: _saving
                          ? null
                          : () async {
                              setState(() => _saving = true);
                              try {
                                await ctrl.api.unarchiveProject(widget.project.id);
                                if (context.mounted) Navigator.of(context).pop(true);
                              } catch (e) {
                                setState(() {
                                  _saving = false;
                                  _error = e.toString();
                                });
                              }
                            },
                      icon: const Icon(Icons.unarchive_outlined, size: 17),
                      label: Text(isZh ? '取消归档并继续协作' : 'Unarchive Project'),
                    ),
                  if (widget.project.isFinished)
                    OutlinedButton.icon(
                      onPressed: _saving
                          ? null
                          : () async {
                              setState(() => _saving = true);
                              try {
                                await ctrl.api.resumeProject(widget.project.id);
                                if (context.mounted) Navigator.of(context).pop(true);
                              } catch (e) {
                                setState(() {
                                  _saving = false;
                                  _error = e.toString();
                                });
                              }
                            },
                      icon: const Icon(Icons.play_arrow_rounded, size: 17),
                      label: Text(isZh ? '恢复已完结项目' : 'Resume Finished Project'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
