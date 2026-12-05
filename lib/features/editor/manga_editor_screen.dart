import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/desktop/desktop_tray_service.dart';
import '../../core/models/editor_shortcuts.dart';
import '../../core/models/moeflow_models.dart';
import '../../core/network/moeflow_api_exception.dart';
import '../../core/network/moeflow_image_cache.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../shared/widgets/editor_shortcuts_dialog.dart';
import '../../shared/widgets/moeflow_chrome.dart';
import '../project/ai_translate_sheet.dart';

enum _CanvasTool {
  panSelect,
  addInside,
  addOutside,
}

enum _WorkbenchTab {
  translate,
  proofread,
  overview,
}

class MangaEditorScreen extends StatefulWidget {
  const MangaEditorScreen({
    super.key,
    required this.project,
    required this.target,
    required this.initialFile,
    required this.projectImages,
  });

  final MoeflowProject project;
  final MoeflowTarget target;
  final MoeflowFile initialFile;
  final List<MoeflowFile> projectImages;

  @override
  State<MangaEditorScreen> createState() => _MangaEditorScreenState();
}

class _MangaEditorScreenState extends State<MangaEditorScreen> {
  final GlobalKey _canvasStackKey = GlobalKey();
  final TransformationController _zoomCtrl = TransformationController();
  final TextEditingController _myTransCtrl = TextEditingController();
  final TextEditingController _proofreadCtrl = TextEditingController();
  final FocusNode _myTransFocus = FocusNode();
  final FocusNode _proofreadFocus = FocusNode();
  final ScrollController _quickPunctScrollCtrl = ScrollController();

  late MoeflowFile _currentFile;
  List<SourceMarker> _sources = const [];
  String? _selectedSourceId;
  String? _draggingSourceId;
  String? _hoveredSourceId;
  Offset _dragGrabOffsetViewport = Offset.zero;

  _CanvasTool _canvasTool = _CanvasTool.panSelect;
  _WorkbenchTab _activeTab = _WorkbenchTab.translate;
  bool _showOverlayPreview = false;
  bool _showDesktopFilmstrip = false;
  double _portraitCanvasFraction = 0.50;
  double _desktopBottomEditorHeight = 250.0;

  bool _loadingSources = true;
  bool _savingIndicator = false;
  String? _error;

  Size? _naturalImageSize;
  ImageStream? _imageStream;
  ImageStreamListener? _imageStreamListener;

  Timer? _myTransDebounce;

  static const List<(String, String, int)> _quickPunctuations = [
    ('「」', '「」', 1),
    ('『』', '『』', 1),
    ('……', '……', 2),
    ('——', '——', 2),
    ('！？', '！？', 2),
    ('～', '～', 1),
    ('・', '・', 1),
    ('♡', '♡', 1),
    ('☆', '☆', 1),
    ('★', '★', 1),
    ('♪', '♪', 1),
    ('♬', '♬', 1),
    ('（）', '（）', 1),
    ('※', '※', 1),
    ('○', '○', 1),
    ('●', '●', 1),
    ('〆', '〆', 1),
  ];

  @override
  void initState() {
    super.initState();
    _currentFile = widget.initialFile;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPage(_currentFile));
  }

  @override
  void dispose() {
    _myTransDebounce?.cancel();
    _detachImageListener();
    _zoomCtrl.dispose();
    _myTransCtrl.dispose();
    _proofreadCtrl.dispose();
    _myTransFocus.dispose();
    _proofreadFocus.dispose();
    _quickPunctScrollCtrl.dispose();
    super.dispose();
  }

  void _detachImageListener() {
    if (_imageStream != null && _imageStreamListener != null) {
      _imageStream!.removeListener(_imageStreamListener!);
    }
    _imageStream = null;
    _imageStreamListener = null;
  }

  void _resolveNaturalImageDimensions(String imageUrl) {
    _detachImageListener();
    if (imageUrl.isEmpty) return;
    final provider = CachedNetworkImageProvider(
      imageUrl,
      cacheManager: MoeflowImageCacheManager.instance,
    );
    final stream = provider.resolve(const ImageConfiguration());
    final listener = ImageStreamListener((info, _) {
      if (!mounted) return;
      final nextSize = Size(
        info.image.width.toDouble(),
        info.image.height.toDouble(),
      );
      if (_naturalImageSize != nextSize) {
        setState(() => _naturalImageSize = nextSize);
      }
    });
    _imageStream = stream;
    _imageStreamListener = listener;
    stream.addListener(listener);
  }

  int get _currentFileIndex =>
      widget.projectImages.indexWhere((f) => f.id == _currentFile.id);

  List<SourceMarker> get _textSources => _sources.where((s) => !s.isAuthor).toList();

  SourceMarker? get _selectedSource =>
      _sources.where((s) => s.id == _selectedSourceId).firstOrNull;

  Future<void> _loadPage(MoeflowFile file) async {
    _myTransDebounce?.cancel();
    setState(() {
      _currentFile = file;
      _loadingSources = true;
      _error = null;
      _draggingSourceId = null;
      _hoveredSourceId = null;
      _naturalImageSize = null;
      _zoomCtrl.value = Matrix4.identity();
    });

    final ctrl = MoeflowScope.read(context);
    final resolvedUrl = ctrl.api.resolveUrl(file.url);
    _resolveNaturalImageDimensions(resolvedUrl);

    try {
      final results = await Future.wait([
        ctrl.api.getFile(file.id, targetId: widget.target.id),
        ctrl.api.getFileSources(fileId: file.id, targetId: widget.target.id),
      ]);
      if (!mounted) return;
      final freshFile = results[0] as MoeflowFile;
      final ordered = results[1] as List<SourceMarker>;
      final firstSelectable = ordered.where((s) => !s.isAuthor).firstOrNull ?? ordered.firstOrNull;

      setState(() {
        _currentFile = freshFile;
        _sources = ordered;
        _loadingSources = false;
      });
      _selectSource(firstSelectable);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loadingSources = false;
      });
    }
  }

  void _selectSource(SourceMarker? src) {
    _myTransDebounce?.cancel();
    setState(() {
      _selectedSourceId = src?.id;
      _myTransCtrl.text = src?.myTranslation?.content ?? '';
      final best = src?.bestTranslation;
      _proofreadCtrl.text = best != null
          ? (best.proofreadContent.isNotEmpty ? best.proofreadContent : best.content)
          : '';
    });
  }

  void _resetZoom() {
    _zoomCtrl.value = Matrix4.identity();
  }

  void _zoomBy(double factor) {
    final current = _zoomCtrl.value.getMaxScaleOnAxis();
    final next = (current * factor).clamp(0.8, 6.0);
    final ratio = next / current;
    _zoomCtrl.value = _zoomCtrl.value.clone()..scaleByDouble(ratio, ratio, ratio, 1.0);
  }

  Future<void> _handleCanvasTapUp(
    TapUpDetails details,
    Size renderedRectSize,
    Offset renderedTopLeft, {
    int? forcePositionType,
    bool allowPanSelectAsInside = false,
  }) async {
    if (forcePositionType == null &&
        _canvasTool == _CanvasTool.panSelect &&
        !allowPanSelectAsInside) {
      return;
    }
    final ctrl = MoeflowScope.read(context);
    final isAdmin = ctrl.currentUser?.admin == true;
    if (!widget.project.isWorking ||
        !widget.project.can(MoeflowPermissions.addLabel, isSiteAdmin: isAdmin)) {
      return;
    }

    final stackBox = _canvasStackKey.currentContext?.findRenderObject() as RenderBox?;
    final Offset scenePoint;
    if (stackBox != null) {
      final viewportLocal = stackBox.globalToLocal(details.globalPosition);
      scenePoint = _zoomCtrl.toScene(viewportLocal);
    } else {
      scenePoint = details.localPosition;
    }

    final localInImage = scenePoint - renderedTopLeft;
    if (localInImage.dx < 0 ||
        localInImage.dy < 0 ||
        localInImage.dx > renderedRectSize.width ||
        localInImage.dy > renderedRectSize.height) {
      return;
    }

    final normX = (localInImage.dx / renderedRectSize.width).clamp(0.0, 1.0);
    final normY = (localInImage.dy / renderedRectSize.height).clamp(0.0, 1.0);
    final posType = forcePositionType ?? (_canvasTool == _CanvasTool.addOutside ? 2 : 1);

    setState(() => _savingIndicator = true);
    try {
      final created = await ctrl.api.createSource(
        fileId: _currentFile.id,
        x: normX,
        y: normY,
        positionType: posType,
      );
      // Record current user as translator (accumulated with 顿号 on backend)
      final myName = ctrl.currentUser?.name ?? '';
      if (myName.isNotEmpty) {
        unawaited(
          ctrl.api.updateFileRoles(fileId: _currentFile.id, translator: myName).catchError(
                (_) => _currentFile,
              ),
        );
      }

      if (!mounted) return;
      final nextList = SourceMarker.orderForDisplay([..._sources, created]);
      setState(() {
        _sources = nextList;
        _savingIndicator = false;
      });
      _selectSource(created);
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingIndicator = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _persistMarkerMove(SourceMarker marker) async {
    if (marker.isAuthor) return;
    final ctrl = MoeflowScope.read(context);
    setState(() => _savingIndicator = true);
    try {
      await ctrl.api.editSource(sourceId: marker.id, x: marker.x, y: marker.y);
    } on MoeflowApiException catch (e) {
      if (e.isSourceNotExist && mounted) {
        setState(() {
          _sources = _sources.where((s) => s.id != marker.id).toList();
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _savingIndicator = false);
  }

  void _onMyTranslationChanged(String value) {
    final src = _selectedSource;
    if (src == null || src.isAuthor) return;
    _myTransDebounce?.cancel();
    _myTransDebounce = Timer(
      const Duration(milliseconds: 500),
      () => _saveMyTranslationNow(src.id, value),
    );
  }

  Future<void> _saveMyTranslationNow(String sourceId, String content) async {
    final ctrl = MoeflowScope.read(context);
    if (!mounted) return;
    setState(() => _savingIndicator = true);
    try {
      final saved = await ctrl.api.upsertMyTranslation(
        sourceId: sourceId,
        targetId: widget.target.id,
        content: content,
      );
      if (!mounted) return;
      setState(() {
        _sources = [
          for (final s in _sources)
            if (s.id == sourceId) s.copyWith(myTranslation: saved) else s,
        ];
        _savingIndicator = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingIndicator = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _saveProofreadAndApprove(TranslationItem item, {required bool selectIt}) async {
    final src = _selectedSource;
    if (src == null || src.isAuthor) return;
    final ctrl = MoeflowScope.read(context);
    setState(() => _savingIndicator = true);
    try {
      final updated = await ctrl.api.editTranslation(
        translationId: item.id,
        proofreadContent: _proofreadCtrl.text,
        selected: selectIt,
      );
      if (selectIt) {
        final myName = ctrl.currentUser?.name ?? '';
        if (myName.isNotEmpty) {
          unawaited(
            ctrl.api.updateFileRoles(fileId: _currentFile.id, proofreader: myName).catchError(
                  (_) => _currentFile,
                ),
          );
        }
      }
      final refreshed = await ctrl.api.getFileSources(
        fileId: _currentFile.id,
        targetId: widget.target.id,
      );
      if (!mounted) return;
      setState(() {
        _sources = refreshed;
        _savingIndicator = false;
      });
      final nextSelected = refreshed.where((s) => s.id == updated.sourceId).firstOrNull;
      if (nextSelected != null) _selectSource(nextSelected);
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingIndicator = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _batchApproveAllBestTranslations() async {
    final ctrl = MoeflowScope.read(context);
    final pairs = <({String sourceId, String translationId})>[];
    for (final s in _textSources) {
      final best = s.bestTranslation;
      if (best != null && !best.selected) {
        pairs.add((sourceId: s.id, translationId: best.id));
      }
    }
    if (pairs.isEmpty) return;

    setState(() => _savingIndicator = true);
    try {
      final updatedSources = await ctrl.api.batchSelectTranslations(
        fileId: _currentFile.id,
        selections: pairs,
      );
      final myName = ctrl.currentUser?.name ?? '';
      if (myName.isNotEmpty) {
        unawaited(
          ctrl.api.updateFileRoles(fileId: _currentFile.id, proofreader: myName).catchError(
                (_) => _currentFile,
              ),
        );
      }
      if (!mounted) return;
      setState(() {
        _sources = updatedSources;
        _savingIndicator = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingIndicator = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _togglePositionType(SourceMarker marker) async {
    if (marker.isAuthor) return;
    final ctrl = MoeflowScope.read(context);
    final nextType = marker.positionType == 1 ? 2 : 1;
    setState(() {
      _sources = [
        for (final s in _sources)
          if (s.id == marker.id) s.copyWith(positionType: nextType) else s,
      ];
    });
    try {
      await ctrl.api.editSource(sourceId: marker.id, positionType: nextType);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _moveSourceRank(int textIdx, int delta) async {
    final list = _textSources;
    final targetIdx = textIdx + delta;
    if (targetIdx < 0 || targetIdx >= list.length) return;
    final moving = list[textIdx];
    final nextIdOrEnd = delta < 0
        ? list[targetIdx].id
        : (targetIdx + 1 < list.length ? list[targetIdx + 1].id : 'end');

    final ctrl = MoeflowScope.read(context);
    setState(() => _savingIndicator = true);
    try {
      await ctrl.api.rerankSource(sourceId: moving.id, nextSourceIdOrEnd: nextIdOrEnd);
      final refreshed = await ctrl.api.getFileSources(
        fileId: _currentFile.id,
        targetId: widget.target.id,
      );
      if (!mounted) return;
      setState(() {
        _sources = refreshed;
        _savingIndicator = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingIndicator = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _deleteMarker(SourceMarker marker) async {
    if (marker.isAuthor) return;
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    final hasLiveDraft = marker.id == _selectedSourceId &&
        (_myTransCtrl.text.trim().isNotEmpty || _proofreadCtrl.text.trim().isNotEmpty);
    final hasContext = hasLiveDraft ||
        (marker.myTranslation?.displayText.trim().isNotEmpty ?? false) ||
        marker.translations.any((t) => t.displayText.trim().isNotEmpty) ||
        marker.content.trim().isNotEmpty ||
        marker.tips.isNotEmpty ||
        marker.hasOtherLanguageTranslation;

    if (hasContext) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(isZh ? '删除标号？' : 'Delete Marker?'),
          content: Text(
            isZh
                ? '该标号下已有内容/译文，确定删除吗？'
                : 'This marker contains context or translations. Delete anyway?',
          ),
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
      if (ok != true || !mounted) return;
    }

    if (_selectedSourceId == marker.id) {
      _myTransDebounce?.cancel();
    }
    setState(() => _savingIndicator = true);
    try {
      await ctrl.api.deleteSource(marker.id);
      if (!mounted) return;
      final remaining = _sources.where((s) => s.id != marker.id).toList();
      setState(() {
        _sources = remaining;
        _savingIndicator = false;
      });
      if (_selectedSourceId == marker.id) {
        _selectSource(remaining.where((s) => !s.isAuthor).firstOrNull ?? remaining.firstOrNull);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingIndicator = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  void _insertQuickSymbol(String symbol, int cursorOffsetInside) {
    final activeController =
        _activeTab == _WorkbenchTab.proofread ? _proofreadCtrl : _myTransCtrl;
    final text = activeController.text;
    final sel = activeController.selection;
    final start = sel.start >= 0 ? sel.start : text.length;
    final end = sel.end >= 0 ? sel.end : text.length;

    if (start != end && symbol.length == 2 && cursorOffsetInside == 1) {
      // Wrap selected text in brackets e.g. 「selected」
      final wrapped = '${symbol[0]}${text.substring(start, end)}${symbol[1]}';
      final nextText = text.replaceRange(start, end, wrapped);
      activeController.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: start + wrapped.length),
      );
    } else {
      final nextText = text.replaceRange(start, end, symbol);
      activeController.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: start + cursorOffsetInside),
      );
    }

    if (_activeTab == _WorkbenchTab.translate) {
      _onMyTranslationChanged(activeController.text);
    }
  }

  void _stepMarker(int delta, {bool wrap = false, bool keepTextFocus = false}) {
    final list = _textSources;
    if (list.isEmpty) return;
    final currIdx = list.indexWhere((s) => s.id == _selectedSourceId);
    int nextIdx;
    if (currIdx < 0) {
      nextIdx = delta >= 0 ? 0 : list.length - 1;
    } else if (wrap) {
      nextIdx = (currIdx + delta) % list.length;
      if (nextIdx < 0) nextIdx += list.length;
    } else {
      nextIdx = (currIdx + delta).clamp(0, list.length - 1);
    }
    final wasTransFocused = _myTransFocus.hasFocus;
    final wasProofFocused = _proofreadFocus.hasFocus;
    _selectSource(list[nextIdx]);
    if (keepTextFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (wasProofFocused) {
          _proofreadFocus.requestFocus();
        } else if (wasTransFocused) {
          _myTransFocus.requestFocus();
        }
      });
    }
  }

  VoidCallback _shortcutActionCallback(
    EditorShortcutAction action,
    int pageIdx,
    bool hasPrevPage,
    bool hasNextPage,
  ) {
    return switch (action) {
      EditorShortcutAction.nextMarker =>
        () => _stepMarker(1, wrap: true, keepTextFocus: true),
      EditorShortcutAction.prevMarker =>
        () => _stepMarker(-1, wrap: true, keepTextFocus: true),
      EditorShortcutAction.prevPage => () {
          if (hasPrevPage) _loadPage(widget.projectImages[pageIdx - 1]);
        },
      EditorShortcutAction.nextPage => () {
          if (hasNextPage) _loadPage(widget.projectImages[pageIdx + 1]);
        },
      EditorShortcutAction.altPrevMarker => () => _stepMarker(-1),
      EditorShortcutAction.altNextMarker => () => _stepMarker(1),
      EditorShortcutAction.zoomIn => () => _zoomBy(1.25),
      EditorShortcutAction.zoomOut => () => _zoomBy(0.8),
      EditorShortcutAction.resetZoom => _resetZoom,
      EditorShortcutAction.minimizeToTray => () {
          DesktopTrayService.instance.minimizeToTray();
        },
    };
  }

  KeyEventResult _handleEditorTabKey(FocusNode node, KeyEvent event) {
    if (!mounted) return KeyEventResult.ignored;
    final size = MediaQuery.sizeOf(context);
    final isWideLandscape = size.width >= 760 && size.width > size.height;
    if (!isWideLandscape) return KeyEventResult.ignored;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey != LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }

    final ctrl = MoeflowScope.read(context);
    final pageIdx = _currentFileIndex;
    final hasPrevPage = pageIdx > 0;
    final hasNextPage = pageIdx >= 0 && pageIdx < widget.projectImages.length - 1;
    final shortcuts = ctrl.editorShortcuts;

    for (final action in EditorShortcutAction.values) {
      final binding = shortcuts.bindingFor(action);
      if (binding.isTabKey && binding.matchesKeyEvent(event)) {
        _shortcutActionCallback(action, pageIdx, hasPrevPage, hasNextPage)();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;
    final isAdmin = ctrl.currentUser?.admin == true;
    final pageIdx = _currentFileIndex;
    final hasPrevPage = pageIdx > 0;
    final hasNextPage = pageIdx >= 0 && pageIdx < widget.projectImages.length - 1;

    final screenSize = MediaQuery.sizeOf(context);
    final isWideLandscape = screenSize.width >= 760 && screenSize.width > screenSize.height;
    final shortcuts = ctrl.editorShortcuts;

    final Map<ShortcutActivator, VoidCallback> shortcutBindings = isWideLandscape
        ? {
            for (final action in EditorShortcutAction.values)
              if (!shortcuts.bindingFor(action).isTabKey)
                shortcuts.bindingFor(action).toSingleActivator():
                    _shortcutActionCallback(action, pageIdx, hasPrevPage, hasNextPage),
          }
        : <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () => _stepMarker(-1),
            const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () => _stepMarker(1),
            const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true): () {
              if (hasPrevPage) _loadPage(widget.projectImages[pageIdx - 1]);
            },
            const SingleActivator(LogicalKeyboardKey.arrowRight, control: true): () {
              if (hasNextPage) _loadPage(widget.projectImages[pageIdx + 1]);
            },
            const SingleActivator(LogicalKeyboardKey.equal, control: true): () => _zoomBy(1.25),
            const SingleActivator(LogicalKeyboardKey.minus, control: true): () => _zoomBy(0.8),
            const SingleActivator(LogicalKeyboardKey.digit0, control: true): _resetZoom,
          };

    return CallbackShortcuts(
      bindings: shortcutBindings,
      child: Focus(
        autofocus: true,
        onKeyEvent: _handleEditorTabKey,
        child: Scaffold(
          appBar: isWideLandscape
              ? null
              : AppBar(
                  titleSpacing: 4,
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _currentFile.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        pageIdx >= 0
                            ? '${pageIdx + 1} / ${widget.projectImages.length} · ${widget.target.language.displayName(isZh)}'
                            : widget.target.language.displayName(isZh),
                        style: TextStyle(color: tokens.textMuted, fontSize: 11.5),
                      ),
                    ],
                  ),
                  actions: [
                    if (_savingIndicator)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Center(
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: isZh ? '上一页' : 'Previous Page',
                      onPressed: hasPrevPage
                          ? () => _loadPage(widget.projectImages[pageIdx - 1])
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    IconButton(
                      tooltip: isZh ? '下一页' : 'Next Page',
                      onPressed: hasNextPage
                          ? () => _loadPage(widget.projectImages[pageIdx + 1])
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                    IconButton(
                      tooltip: isZh ? '切换译文气泡预览' : 'Toggle text overlay',
                      onPressed: () =>
                          setState(() => _showOverlayPreview = !_showOverlayPreview),
                      icon: Icon(
                        _showOverlayPreview
                            ? Icons.subtitles_rounded
                            : Icons.subtitles_off_outlined,
                        color: _showOverlayPreview ? tokens.primaryAccent : null,
                      ),
                    ),
                    if (widget.project.isWorking &&
                        widget.project.can(MoeflowPermissions.addTra, isSiteAdmin: isAdmin))
                      IconButton(
                        tooltip: isZh ? 'AI 翻译本页' : 'AI Translate Page',
                        onPressed: () async {
                          final changed = await showModalBottomSheet<bool>(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            builder: (_) => AiTranslateSheet(
                              files: [_currentFile],
                              target: widget.target,
                            ),
                          );
                          if (changed == true && mounted) {
                            _loadPage(_currentFile);
                          }
                        },
                        icon: const Icon(Icons.auto_awesome_rounded),
                      ),
                  ],
                ),
          body: _error != null
              ? MoeflowEmptyOrErrorView(
                  icon: Icons.broken_image_outlined,
                  title: isZh ? '加载页稿失败' : 'Failed to load page',
                  message: _error,
                  actionLabel: isZh ? '重试' : 'Retry',
                  onAction: () => _loadPage(_currentFile),
                  isError: true,
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    if (isWideLandscape) {
                      return _buildDesktopWebWorkbench(
                        ctrl: ctrl,
                        tokens: tokens,
                        isZh: isZh,
                        isAdmin: isAdmin,
                        pageIdx: pageIdx,
                        hasPrevPage: hasPrevPage,
                        hasNextPage: hasNextPage,
                        maxHeight: constraints.maxHeight,
                      );
                    }

                    final canvasPane = _buildCanvasSection(ctrl, tokens, isZh, isAdmin);
                    final workbenchPane = _buildWorkbenchSection(ctrl, tokens, isZh, isAdmin);
                    final canvasHeight =
                        (constraints.maxHeight * _portraitCanvasFraction)
                            .clamp(180.0, constraints.maxHeight - 210.0);

                    return Column(
                      children: [
                        SizedBox(height: canvasHeight, child: canvasPane),
                        // Resizable Drag Handle (Portrait Mobile)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragUpdate: (d) {
                            setState(() {
                              _portraitCanvasFraction =
                                  ((canvasHeight + d.delta.dy) / constraints.maxHeight)
                                      .clamp(0.26, 0.72);
                            });
                          },
                          child: Container(
                            height: 18,
                            color: tokens.elevated,
                            alignment: Alignment.center,
                            child: Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: tokens.borderStrong,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                        Expanded(child: workbenchPane),
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }

  /// PC / Landscape full-bleed workbench mirroring original MoeFlow web `ImageTranslator.tsx`.
  Widget _buildDesktopWebWorkbench({
    required MoeflowAppController ctrl,
    required MoeflowThemeTokens tokens,
    required bool isZh,
    required bool isAdmin,
    required int pageIdx,
    required bool hasPrevPage,
    required bool hasNextPage,
    required double maxHeight,
  }) {
    final textCount = _textSources.length;
    final translatedCount = _textSources.where((s) => s.isTranslated).length;
    final checkedCount = _textSources.where((s) => s.isChecked).length;

    return Row(
      children: [
        // Collapsible Left Page Filmstrip (ImageSelect visual sidebar)
        if (_showDesktopFilmstrip) ...[
          Container(
            width: 148,
            color: tokens.surface,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 6, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          isZh
                              ? '页稿 (${widget.projectImages.length})'
                              : 'Pages (${widget.projectImages.length})',
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _showDesktopFilmstrip = false),
                        icon: const Icon(Icons.close_rounded, size: 17),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: tokens.border),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.all(8),
                    itemCount: widget.projectImages.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final img = widget.projectImages[idx];
                      final active = img.id == _currentFile.id;
                      final thumb = (!img.isGeneratingCover && img.coverUrl.isNotEmpty)
                          ? ctrl.api.resolveUrl(img.coverUrl)
                          : '';
                      return InkWell(
                        onTap: () => _loadPage(img),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: active ? tokens.componentSelected : tokens.elevated,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: active
                                  ? tokens.focusRing
                                  : (img.isTypesetCompleted
                                      ? tokens.typesetDoneBorder
                                      : tokens.border),
                              width: active ? 1.8 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(5),
                                child: SizedBox(
                                  height: 92,
                                  child: thumb.isNotEmpty
                                      ? CachedNetworkImage(
                                          cacheManager: MoeflowImageCacheManager.instance,
                                          imageUrl: thumb,
                                          fit: BoxFit.cover,
                                        )
                                      : ColoredBox(
                                          color: tokens.canvas,
                                          child: Center(
                                            child: Text(
                                              '#${idx + 1}',
                                              style: TextStyle(color: tokens.textMuted),
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${idx + 1}. ${img.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: tokens.textPrimary,
                                  fontSize: 11,
                                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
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
            ),
          ),
          VerticalDivider(width: 1, color: tokens.border),
        ],

        // Center Full-Bleed Dark Studio Canvas + Floating Web Controls
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildCanvasSection(
                ctrl,
                tokens,
                isZh,
                isAdmin,
                darkStudioBackground: true,
                isDesktopCanvas: true,
              ),

              // Top-Left Floating Toolbar (Back + Filmstrip + Page Selector + AI + Overlay)
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    Card(
                      elevation: 3,
                      margin: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: tokens.border),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: isZh ? '返回项目页稿列表' : 'Back to Files',
                              onPressed: () => Navigator.of(context).maybePop(),
                              icon: const Icon(Icons.arrow_back_rounded, size: 19),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: isZh ? '展开/收起页稿缩略图栏' : 'Toggle Page Strip',
                              onPressed: () => setState(
                                () => _showDesktopFilmstrip = !_showDesktopFilmstrip,
                              ),
                              icon: Icon(
                                Icons.view_sidebar_outlined,
                                size: 19,
                                color: _showDesktopFilmstrip ? tokens.primaryAccent : null,
                              ),
                            ),
                            const SizedBox(width: 4),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 220),
                              child: DropdownButton<String>(
                                value: widget.projectImages.any((f) => f.id == _currentFile.id)
                                    ? _currentFile.id
                                    : null,
                                isExpanded: true,
                                isDense: true,
                                underline: const SizedBox.shrink(),
                                items: [
                                  for (int i = 0; i < widget.projectImages.length; i++)
                                    DropdownMenuItem(
                                      value: widget.projectImages[i].id,
                                      child: Text(
                                        '${i + 1}. ${widget.projectImages[i].name}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                ],
                                onChanged: (nextId) {
                                  final next = widget.projectImages
                                      .where((f) => f.id == nextId)
                                      .firstOrNull;
                                  if (next != null && next.id != _currentFile.id) {
                                    _loadPage(next);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (_savingIndicator)
                              const Padding(
                                padding: EdgeInsets.only(right: 6),
                                child: SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    Card(
                      elevation: 3,
                      margin: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: tokens.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: isZh ? '译文气泡预览' : 'Toggle text overlay',
                            onPressed: () =>
                                setState(() => _showOverlayPreview = !_showOverlayPreview),
                            icon: Icon(
                              _showOverlayPreview
                                  ? Icons.subtitles_rounded
                                  : Icons.subtitles_off_outlined,
                              size: 19,
                              color: _showOverlayPreview ? tokens.primaryAccent : null,
                            ),
                          ),
                          if (widget.project.isWorking &&
                              widget.project.can(MoeflowPermissions.addTra, isSiteAdmin: isAdmin))
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: isZh ? 'AI 翻译本页' : 'AI Translate Page',
                              onPressed: () async {
                                final changed = await showModalBottomSheet<bool>(
                                  context: context,
                                  isScrollControlled: true,
                                  useSafeArea: true,
                                  builder: (_) => AiTranslateSheet(
                                    files: [_currentFile],
                                    target: widget.target,
                                  ),
                                );
                                if (changed == true && mounted) {
                                  _loadPage(_currentFile);
                                }
                              },
                              icon: const Icon(Icons.auto_awesome_rounded, size: 19),
                            ),
                          IconButton(
                            key: const Key('editor_shortcuts_btn'),
                            visualDensity: VisualDensity.compact,
                            tooltip: isZh ? '快捷键设置' : 'Keyboard Shortcuts',
                            onPressed: () => EditorShortcutsDialog.show(context),
                            icon: const Icon(Icons.keyboard_alt_outlined, size: 19),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Bottom-Center Floating Paging Pill (ImageViewerPagingPanel)
              if (widget.projectImages.length > 1)
                Positioned(
                  bottom: 10,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Card(
                      elevation: 3,
                      margin: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(color: tokens.border),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip:
                                  '${isZh ? '上一页' : 'Prev Page'} (${ctrl.editorShortcuts.bindingFor(EditorShortcutAction.prevPage).displayLabel})',
                              onPressed: hasPrevPage
                                  ? () => _loadPage(widget.projectImages[pageIdx - 1])
                                  : null,
                              icon: const Icon(Icons.chevron_left_rounded, size: 20),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Text(
                                '${pageIdx + 1} / ${widget.projectImages.length}',
                                style: TextStyle(
                                  color: tokens.textPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip:
                                  '${isZh ? '下一页' : 'Next Page'} (${ctrl.editorShortcuts.bindingFor(EditorShortcutAction.nextPage).displayLabel})',
                              onPressed: hasNextPage
                                  ? () => _loadPage(widget.projectImages[pageIdx + 1])
                                  : null,
                              icon: const Icon(Icons.chevron_right_rounded, size: 20),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),

        VerticalDivider(width: 1, color: tokens.border),

        // Right 416px Docked `ImageSourceViewer` Column (List on top + Resizable Editor Drawer below)
        SizedBox(
          width: 416,
          child: Container(
            color: tokens.surface,
            child: _loadingSources
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Mode Control + Live Page Stats Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SegmentedButton<_WorkbenchTab>(
                              segments: [
                                ButtonSegment(
                                  value: _WorkbenchTab.translate,
                                  label: Text(ctrl.strings.t('editor.modeTranslate')),
                                ),
                                if (widget.project.withProofread)
                                  ButtonSegment(
                                    value: _WorkbenchTab.proofread,
                                    label: Text(ctrl.strings.t('editor.modeProofread')),
                                  ),
                                ButtonSegment(
                                  value: _WorkbenchTab.overview,
                                  label: Text(ctrl.strings.t('editor.modeOverview')),
                                ),
                              ],
                              selected: {
                                (!widget.project.withProofread &&
                                        _activeTab == _WorkbenchTab.proofread)
                                    ? _WorkbenchTab.translate
                                    : _activeTab,
                              },
                              onSelectionChanged: (sel) =>
                                  setState(() => _activeTab = sel.first),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Text(
                                  isZh
                                      ? '标号 $textCount · 已译 $translatedCount${widget.project.withProofread ? ' · 已校 $checkedCount' : ''}'
                                      : 'Markers $textCount · TL $translatedCount${widget.project.withProofread ? ' · PR $checkedCount' : ''}',
                                  style: TextStyle(
                                    color: tokens.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    isZh
                                        ? '左+内 · 右+外 · 右删 · ${ctrl.editorShortcuts.bindingFor(EditorShortcutAction.nextMarker).displayLabel}'
                                        : 'L:+In · R:+Out · R-Del · ${ctrl.editorShortcuts.bindingFor(EditorShortcutAction.nextMarker).displayLabel}',
                                    textAlign: TextAlign.right,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: tokens.textMuted, fontSize: 11),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: tokens.border),

                      // Upper Scrollable Full Source List (all markers visible at once!)
                      Expanded(
                        child: _buildDesktopSourceList(tokens, isZh, isAdmin),
                      ),

                      // Docked Resizable Bottom Editor Drawer (Translate / Proofread modes)
                      if (_activeTab != _WorkbenchTab.overview && _selectedSource != null) ...[
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragUpdate: (d) {
                            setState(() {
                              _desktopBottomEditorHeight =
                                  (_desktopBottomEditorHeight - d.delta.dy)
                                      .clamp(190.0, (maxHeight * 0.62).clamp(240.0, 520.0));
                            });
                          },
                          child: Container(
                            height: 14,
                            decoration: BoxDecoration(
                              color: tokens.elevated,
                              border: Border.symmetric(
                                horizontal: BorderSide(color: tokens.border),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Container(
                              width: 44,
                              height: 3.5,
                              decoration: BoxDecoration(
                                color: tokens.borderStrong,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          height: _desktopBottomEditorHeight,
                          child: _activeTab == _WorkbenchTab.proofread
                              ? _buildProofreadPane(tokens, isZh, isAdmin, isDesktopLayout: true)
                              : _buildTranslatePane(tokens, isZh, isAdmin, isDesktopLayout: true),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  /// Scrollable all-markers list for the right-hand PC `ImageSourceViewer`.
  Widget _buildDesktopSourceList(MoeflowThemeTokens tokens, bool isZh, bool isAdmin) {
    final visible =
        _activeTab == _WorkbenchTab.overview ? _sources : _textSources;

    if (visible.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            isZh
                ? '暂无标号。\n切换画布左下角「+框内 / +框外」点击气泡，或直接在画布上右键添加框外标号。'
                : 'No markers yet.\nUse "+In / +Out" on the canvas or right-click to add an Outside marker.',
            textAlign: TextAlign.center,
            style: TextStyle(color: tokens.textMuted, fontSize: 13, height: 1.5),
          ),
        ),
      );
    }

    if (_activeTab == _WorkbenchTab.overview) {
      return _buildOverviewPane(tokens, isZh, isAdmin);
    }

    return ListView.separated(
      padding: const EdgeInsets.all(10),
      itemCount: visible.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (_, idx) {
        final s = visible[idx];
        final isSelected = s.id == _selectedSourceId;
        final bestText = s.bestTranslation?.displayText ?? '';
        final myText = s.myTranslation?.content ?? '';
        final preview = bestText.isNotEmpty ? bestText : myText;

        return MoeflowPrismCard(
          isSelected: isSelected,
          isTypesetCompleted: s.isChecked && !isSelected,
          onTap: () => _selectSource(s),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          borderRadius: 10,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: s.isOutside ? tokens.outsideMarkerColor : tokens.insideMarkerColor,
                  borderRadius: BorderRadius.circular(s.isOutside ? 6 : 13),
                ),
                child: Text(
                  '${idx + 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  preview.isNotEmpty
                      ? preview
                      : (isZh ? '（待翻译）' : '(Untranslated)'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: preview.isNotEmpty ? tokens.textPrimary : tokens.textMuted,
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              if (s.isChecked)
                Padding(
                  padding: const EdgeInsets.only(left: 6, top: 2),
                  child: Icon(Icons.check_circle_rounded, size: 16, color: tokens.successColor),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCanvasSection(
    MoeflowAppController ctrl,
    MoeflowThemeTokens tokens,
    bool isZh,
    bool isAdmin, {
    bool darkStudioBackground = false,
    bool isDesktopCanvas = false,
  }) {
    final imageUrl = ctrl.api.resolveUrl(_currentFile.url);
    final canAddLabel =
        widget.project.isWorking && widget.project.can(MoeflowPermissions.addLabel, isSiteAdmin: isAdmin);
    final canMoveLabel =
        widget.project.isWorking && widget.project.can(MoeflowPermissions.moveLabel, isSiteAdmin: isAdmin);
    final canDeleteLabel =
        widget.project.isWorking && widget.project.can(MoeflowPermissions.deleteLabel, isSiteAdmin: isAdmin);

    return Container(
      color: darkStudioBackground ? const Color(0xFF202124) : tokens.canvas,
      child: Stack(
        key: _canvasStackKey,
        fit: StackFit.expand,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final natural = _naturalImageSize ?? const Size(1000, 1414);
              final fitted = applyBoxFit(BoxFit.contain, natural, box.biggest);
              final destSize = fitted.destination;
              final topLeft = Offset(
                (box.maxWidth - destSize.width) / 2.0,
                (box.maxHeight - destSize.height) / 2.0,
              );

              return Stack(
                fit: StackFit.expand,
                children: [
                  InteractiveViewer(
                    transformationController: _zoomCtrl,
                    minScale: 0.8,
                    maxScale: 6.0,
                    panEnabled:
                        _canvasTool == _CanvasTool.panSelect && _draggingSourceId == null,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTapUp: (isDesktopCanvas && canAddLabel) ||
                              _canvasTool != _CanvasTool.panSelect
                          ? (details) => _handleCanvasTapUp(
                                details,
                                destSize,
                                topLeft,
                                allowPanSelectAsInside: isDesktopCanvas,
                              )
                          : null,
                      onSecondaryTapUp: canAddLabel
                          ? (details) =>
                              _handleCanvasTapUp(details, destSize, topLeft, forcePositionType: 2)
                          : null,
                      child: SizedBox(
                        width: box.maxWidth,
                        height: box.maxHeight,
                        child: Stack(
                          children: [
                            Positioned(
                              left: topLeft.dx,
                              top: topLeft.dy,
                              width: destSize.width,
                              height: destSize.height,
                              child: imageUrl.isEmpty
                                  ? ColoredBox(color: tokens.elevated)
                                  : CachedNetworkImage(
                                      cacheManager: MoeflowImageCacheManager.instance,
                                      imageUrl: imageUrl,
                                      fit: BoxFit.fill,
                                      placeholder: (_, _) => const Center(
                                        child: CircularProgressIndicator(),
                                      ),
                                      errorWidget: (_, _, _) => Center(
                                        child: Icon(
                                          Icons.broken_image_outlined,
                                          size: 40,
                                          color: tokens.textMuted,
                                        ),
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Crisp viewport-space marker overlay: constant comfortable screen size,
                  // zero gesture competition with InteractiveViewer, and exact 1:1 cursor tracking.
                  ClipRect(
                    child: AnimatedBuilder(
                      animation: _zoomCtrl,
                      builder: (context, _) {
                        var textNumber = 0;
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            for (int i = 0; i < _sources.length; i++)
                              _buildMarkerOverlayItem(
                                marker: _sources[i],
                                displayNumber: _sources[i].isAuthor ? null : (++textNumber),
                                destSize: destSize,
                                topLeft: topLeft,
                                tokens: tokens,
                                canMoveLabel: canMoveLabel,
                                canDeleteLabel: canDeleteLabel,
                                isDesktopCanvas: isDesktopCanvas,
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),

          // Floating Touch Tool Strip (Bottom-Left of Canvas)
          Positioned(
            left: 10,
            bottom: 10,
            child: Card(
              elevation: 2,
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(color: tokens.border),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ToolModeChip(
                      icon: Icons.pan_tool_alt_outlined,
                      label: isZh ? '浏览' : 'Pan',
                      selected: _canvasTool == _CanvasTool.panSelect,
                      activeColor: tokens.primaryAccent,
                      onTap: () => setState(() => _canvasTool = _CanvasTool.panSelect),
                    ),
                    if (canAddLabel) ...[
                      const SizedBox(width: 4),
                      _ToolModeChip(
                        icon: Icons.add_location_alt_outlined,
                        label: isZh ? '+框内' : '+In',
                        selected: _canvasTool == _CanvasTool.addInside,
                        activeColor: tokens.insideMarkerColor,
                        onTap: () => setState(() => _canvasTool = _CanvasTool.addInside),
                      ),
                      const SizedBox(width: 4),
                      _ToolModeChip(
                        icon: Icons.pin_drop_outlined,
                        label: isZh ? '+框外' : '+Out',
                        selected: _canvasTool == _CanvasTool.addOutside,
                        activeColor: tokens.outsideMarkerColor,
                        onTap: () => setState(() => _canvasTool = _CanvasTool.addOutside),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // Zoom Controls (Bottom-Right of Canvas)
          Positioned(
            right: 10,
            bottom: 10,
            child: Card(
              elevation: 2,
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: tokens.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _zoomBy(0.8),
                    icon: const Icon(Icons.remove_rounded, size: 18),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _resetZoom,
                    tooltip: isZh ? '适应窗口' : 'Fit',
                    icon: const Icon(Icons.fit_screen_outlined, size: 17),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _zoomBy(1.25),
                    icon: const Icon(Icons.add_rounded, size: 18),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _updateMarkerFromGlobalPointer(
    String markerId,
    Offset globalPosition,
    Size destSize,
    Offset topLeft,
  ) {
    final stackBox = _canvasStackKey.currentContext?.findRenderObject() as RenderBox?;
    if (stackBox == null || destSize.width <= 0 || destSize.height <= 0) return;

    final viewportPoint = stackBox.globalToLocal(globalPosition) + _dragGrabOffsetViewport;
    final scenePoint = _zoomCtrl.toScene(viewportPoint);
    final nextX = ((scenePoint.dx - topLeft.dx) / destSize.width).clamp(0.0, 1.0);
    final nextY = ((scenePoint.dy - topLeft.dy) / destSize.height).clamp(0.0, 1.0);

    setState(() {
      _sources = [
        for (final s in _sources)
          if (s.id == markerId) s.copyWith(x: nextX, y: nextY) else s,
      ];
    });
  }

  Widget _buildMarkerOverlayItem({
    required SourceMarker marker,
    required int? displayNumber,
    required Size destSize,
    required Offset topLeft,
    required MoeflowThemeTokens tokens,
    required bool canMoveLabel,
    required bool canDeleteLabel,
    required bool isDesktopCanvas,
  }) {
    final isSelected = marker.id == _selectedSourceId;
    final isDragging = marker.id == _draggingSourceId;
    final isHovered = marker.id == _hoveredSourceId;
    final draggable = !marker.isAuthor && canMoveLabel;

    final sceneAnchor = Offset(
      topLeft.dx + marker.x * destSize.width,
      topLeft.dy + marker.y * destSize.height,
    );
    final viewportAnchor = MatrixUtils.transformPoint(_zoomCtrl.value, sceneAnchor);

    final badgeColor = marker.isAuthor
        ? tokens.authorMarkerColor
        : marker.isOutside
            ? tokens.outsideMarkerColor
            : tokens.insideMarkerColor;

    // Comfortable, crisp screen-space badge dimensions (larger on PC for effortless mouse grabbing)
    final double badgeSize = isDesktopCanvas
        ? (isSelected || isDragging ? 38.0 : (isHovered ? 35.0 : 32.0))
        : (isSelected || isDragging ? 32.0 : 27.0);
    final double hitSize = isDesktopCanvas ? 46.0 : 38.0;
    final double hitOffset = (hitSize - badgeSize) / 2.0;

    // Author marker expands from top-left so (0.01, 0.01) is never clipped
    final left = marker.isAuthor
        ? viewportAnchor.dx - hitOffset
        : viewportAnchor.dx - hitSize / 2.0;
    final top = marker.isAuthor
        ? viewportAnchor.dy - hitOffset
        : viewportAnchor.dy - hitSize / 2.0;

    final previewText = marker.isAuthor
        ? marker.content
        : (marker.bestTranslation?.displayText ?? '');
    final showPreview = previewText.trim().isNotEmpty &&
        (_showOverlayPreview || isSelected || (isDesktopCanvas && isHovered));

    return Positioned(
      left: left,
      top: top,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          MouseRegion(
            cursor: draggable
                ? (isDragging ? SystemMouseCursors.grabbing : SystemMouseCursors.grab)
                : SystemMouseCursors.click,
            onEnter: isDesktopCanvas ? (_) => setState(() => _hoveredSourceId = marker.id) : null,
            onExit: isDesktopCanvas
                ? (_) {
                    if (_hoveredSourceId == marker.id) {
                      setState(() => _hoveredSourceId = null);
                    }
                  }
                : null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onTap: () => _selectSource(marker),
              onSecondaryTapUp: (isDesktopCanvas && !marker.isAuthor && canDeleteLabel)
                  ? (_) => _deleteMarker(marker)
                  : null,
              onPanStart: draggable
                  ? (details) {
                      final stackBox =
                          _canvasStackKey.currentContext?.findRenderObject() as RenderBox?;
                      final grabOffset = stackBox != null
                          ? viewportAnchor - stackBox.globalToLocal(details.globalPosition)
                          : Offset.zero;
                      if (!isSelected) _selectSource(marker);
                      setState(() {
                        _draggingSourceId = marker.id;
                        _dragGrabOffsetViewport = grabOffset;
                      });
                    }
                  : null,
              onPanUpdate: draggable
                  ? (details) => _updateMarkerFromGlobalPointer(
                        marker.id,
                        details.globalPosition,
                        destSize,
                        topLeft,
                      )
                  : null,
              onPanEnd: draggable
                  ? (_) {
                      setState(() {
                        _draggingSourceId = null;
                        _dragGrabOffsetViewport = Offset.zero;
                      });
                      final latest = _sources.where((s) => s.id == marker.id).firstOrNull;
                      if (latest != null) _persistMarkerMove(latest);
                    }
                  : null,
              onPanCancel: draggable
                  ? () {
                      if (_draggingSourceId == marker.id) {
                        setState(() {
                          _draggingSourceId = null;
                          _dragGrabOffsetViewport = Offset.zero;
                        });
                      }
                    }
                  : null,
              child: SizedBox(
                width: hitSize,
                height: hitSize,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    // Subtle halo ring for active/dragged marker (like MoeFlow Label__FocusRing)
                    if (isSelected || isDragging)
                      Container(
                        width: badgeSize + 8,
                        height: badgeSize + 8,
                        decoration: BoxDecoration(
                          shape: marker.isOutside ? BoxShape.rectangle : BoxShape.circle,
                          borderRadius:
                              marker.isOutside ? BorderRadius.circular(11) : null,
                          border: Border.all(
                            color: badgeColor.withValues(alpha: 0.72),
                            width: 2.0,
                          ),
                        ),
                      ),
                    Container(
                      width: badgeSize,
                      height: badgeSize,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(
                          alpha: (isSelected || isDragging || isHovered) ? 1.0 : 0.90,
                        ),
                        borderRadius: BorderRadius.circular(
                          marker.isOutside ? 8 : badgeSize / 2,
                        ),
                        border: Border.all(
                          color: Colors.white,
                          width: (isSelected || isDragging) ? 2.6 : 1.8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDragging ? 0.48 : (isSelected ? 0.40 : 0.30),
                            ),
                            blurRadius: isDragging ? 12 : (isSelected ? 8 : 5),
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Text(
                        marker.isAuthor ? '作' : '${displayNumber ?? ''}',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: isDesktopCanvas
                              ? (isSelected || isDragging ? 15.0 : 13.5)
                              : (isSelected || isDragging ? 13.0 : 11.5),
                          fontWeight: FontWeight.w800,
                          height: 1.0,
                        ),
                      ),
                    ),
                    if (marker.isChecked && !marker.isAuthor)
                      Positioned(
                        right: hitOffset - 3,
                        top: hitOffset - 3,
                        child: Container(
                          width: isDesktopCanvas ? 15 : 13,
                          height: isDesktopCanvas ? 15 : 13,
                          decoration: BoxDecoration(
                            color: tokens.successColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.4),
                          ),
                          child: Icon(
                            Icons.check,
                            size: isDesktopCanvas ? 10 : 8,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (showPreview)
            IgnorePointer(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: isDesktopCanvas ? 210 : 165),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.80),
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: Text(
                    previewText,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: isDesktopCanvas ? 12 : 11,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildWorkbenchSection(
    MoeflowAppController ctrl,
    MoeflowThemeTokens tokens,
    bool isZh,
    bool isAdmin,
  ) {
    if (_loadingSources) {
      return const Center(child: CircularProgressIndicator());
    }

    return Container(
      color: tokens.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Mode Switcher Bar (Translate / Proofread / Overview)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: SegmentedButton<_WorkbenchTab>(
                    segments: [
                      ButtonSegment(
                        value: _WorkbenchTab.translate,
                        label: Text(ctrl.strings.t('editor.modeTranslate')),
                      ),
                      if (widget.project.withProofread)
                        ButtonSegment(
                          value: _WorkbenchTab.proofread,
                          label: Text(ctrl.strings.t('editor.modeProofread')),
                        ),
                      ButtonSegment(
                        value: _WorkbenchTab.overview,
                        label: Text(ctrl.strings.t('editor.modeOverview')),
                      ),
                    ],
                    selected: {
                      (!widget.project.withProofread && _activeTab == _WorkbenchTab.proofread)
                          ? _WorkbenchTab.translate
                          : _activeTab,
                    },
                    onSelectionChanged: (sel) => setState(() => _activeTab = sel.first),
                  ),
                ),
              ],
            ),
          ),

          // Quick Numbered Marker Strip for 1-Tap Jumping
          if (_sources.isNotEmpty)
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: _sources.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, idx) {
                  final s = _sources[idx];
                  final selected = s.id == _selectedSourceId;
                  final label = s.isAuthor ? (isZh ? '作' : 'AU') : '#${idx + 1}';
                  return ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '$label${s.isChecked ? '✓' : (s.isTranslated ? '·' : '')}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: selected,
                    onSelected: (_) => _selectSource(s),
                  );
                },
              ),
            ),

          Divider(height: 10, color: tokens.border),

          Expanded(
            child: switch (_activeTab) {
              _WorkbenchTab.translate => _buildTranslatePane(tokens, isZh, isAdmin),
              _WorkbenchTab.proofread => _buildProofreadPane(tokens, isZh, isAdmin),
              _WorkbenchTab.overview => _buildOverviewPane(tokens, isZh, isAdmin),
            },
          ),
        ],
      ),
    );
  }

  void _scrollQuickPunctBy(double delta) {
    if (!_quickPunctScrollCtrl.hasClients) return;
    final pos = _quickPunctScrollCtrl.position;
    final target = (pos.pixels + delta).clamp(0.0, pos.maxScrollExtent);
    _quickPunctScrollCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _buildQuickPunctuationBar(
    MoeflowThemeTokens tokens, {
    bool isDesktopLayout = false,
  }) {
    if (!isDesktopLayout) {
      return SizedBox(
        height: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _quickPunctuations.length,
          separatorBuilder: (_, _) => const SizedBox(width: 6),
          itemBuilder: (_, idx) {
            final p = _quickPunctuations[idx];
            return OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(38, 34),
              ),
              onPressed: () => _insertQuickSymbol(p.$2, p.$3),
              child: Text(p.$1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            );
          },
        ),
      );
    }

    final ctrl = MoeflowScope.of(context);
    final isZh = ctrl.isZh;
    final visible = ctrl.showQuickPunctuation;

    if (!visible) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('pc_toggle_quick_punct_btn'),
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: () => ctrl.setShowQuickPunctuation(true),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
          label: Text(
            isZh ? '展开快捷标点' : 'Show Punctuation Bar',
            style: const TextStyle(fontSize: 11.5),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              isZh ? '快捷标点（滚轮/拖拽/按钮滑动）' : 'Punctuation (wheel / drag / arrows)',
              style: TextStyle(color: tokens.textMuted, fontSize: 11),
            ),
            const Spacer(),
            TextButton.icon(
              key: const Key('pc_toggle_quick_punct_btn'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => ctrl.setShowQuickPunctuation(false),
              icon: const Icon(Icons.keyboard_hide_outlined, size: 14),
              label: Text(
                isZh ? '隐藏' : 'Hide',
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        SizedBox(
          height: 42,
          child: Row(
            children: [
              IconButton(
                key: const Key('pc_quick_punct_prev_btn'),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 32),
                tooltip: isZh ? '向左滑动标点栏' : 'Scroll left',
                onPressed: () => _scrollQuickPunctBy(-160),
                icon: const Icon(Icons.chevron_left_rounded, size: 18),
              ),
              Expanded(
                child: Listener(
                  onPointerSignal: (event) {
                    if (event is PointerScrollEvent && _quickPunctScrollCtrl.hasClients) {
                      final delta = event.scrollDelta.dy != 0
                          ? event.scrollDelta.dy
                          : event.scrollDelta.dx;
                      final pos = _quickPunctScrollCtrl.position;
                      final next = (pos.pixels + delta).clamp(0.0, pos.maxScrollExtent);
                      _quickPunctScrollCtrl.jumpTo(next);
                    }
                  },
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: const {
                        PointerDeviceKind.touch,
                        PointerDeviceKind.mouse,
                        PointerDeviceKind.trackpad,
                        PointerDeviceKind.stylus,
                      },
                    ),
                    child: Scrollbar(
                      controller: _quickPunctScrollCtrl,
                      thumbVisibility: true,
                      child: ListView.separated(
                        key: const Key('pc_quick_punct_listview'),
                        controller: _quickPunctScrollCtrl,
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.only(bottom: 7),
                        itemCount: _quickPunctuations.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 6),
                        itemBuilder: (_, idx) {
                          final p = _quickPunctuations[idx];
                          return OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              minimumSize: const Size(38, 32),
                            ),
                            onPressed: () => _insertQuickSymbol(p.$2, p.$3),
                            child: Text(
                              p.$1,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const Key('pc_quick_punct_next_btn'),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 32),
                tooltip: isZh ? '向右滑动标点栏' : 'Scroll right',
                onPressed: () => _scrollQuickPunctBy(160),
                icon: const Icon(Icons.chevron_right_rounded, size: 18),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTranslatePane(
    MoeflowThemeTokens tokens,
    bool isZh,
    bool isAdmin, {
    bool isDesktopLayout = false,
  }) {
    final src = _selectedSource;
    if (src == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            isZh
                ? '尚无标号。切换画布左下角「+框内 / +框外」点击气泡即可添加标号！'
                : 'No markers yet. Select "+In" or "+Out" on the canvas and tap speech bubbles to add markers!',
            textAlign: TextAlign.center,
            style: TextStyle(color: tokens.textMuted),
          ),
        ),
      );
    }

    if (src.isAuthor) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: MoeflowPrismCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isZh ? '作者信息标号（只读 · 导出为第 3 组）' : 'Author Credit Marker (Read-only · Group 3)',
                style: TextStyle(
                  color: tokens.authorMarkerColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(src.content, style: TextStyle(color: tokens.textPrimary, fontSize: 14)),
            ],
          ),
        ),
      );
    }

    final canEditTra =
        widget.project.isWorking && widget.project.can(MoeflowPermissions.addTra, isSiteAdmin: isAdmin);
    final canEditSrc =
        widget.project.isWorking && widget.project.can(MoeflowPermissions.moveLabel, isSiteAdmin: isAdmin);
    final displayIdx = _textSources.indexWhere((s) => s.id == src.id) + 1;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: src.isOutside ? tokens.outsideMarkerColor : tokens.insideMarkerColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '#$displayIdx · ${src.isOutside ? (isZh ? '框外' : 'OUT') : (isZh ? '框内' : 'IN')}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (canEditSrc)
                TextButton.icon(
                  onPressed: () => _togglePositionType(src),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                  label: Text(isZh ? '切换框内/外' : 'Flip In/Out', style: const TextStyle(fontSize: 12)),
                ),
              const Spacer(),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: isZh ? '上一条标号' : 'Prev marker',
                onPressed: () => _stepMarker(-1),
                icon: const Icon(Icons.arrow_upward_rounded, size: 18),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: isZh ? '下一条标号' : 'Next marker',
                onPressed: () => _stepMarker(1),
                icon: const Icon(Icons.arrow_downward_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Quick Punctuation Bar
          if (canEditTra) ...[
            _buildQuickPunctuationBar(tokens, isDesktopLayout: isDesktopLayout),
            const SizedBox(height: 8),
          ],

          // My Translation Input
          TextField(
            controller: _myTransCtrl,
            focusNode: _myTransFocus,
            enabled: canEditTra,
            minLines: 2,
            maxLines: 4,
            onChanged: _onMyTranslationChanged,
            decoration: InputDecoration(
              labelText: isZh ? '我的翻译（自动保存）' : 'My Translation (auto-saves)',
              alignLabelWithHint: true,
            ),
          ),

          // Teammates' Translations
          if (src.translations.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              isZh ? '其他成员译文' : 'Teammates\' Translations',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            for (final tr in src.translations)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: tokens.elevated,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: tr.selected ? tokens.successColor : tokens.border,
                  ),
                ),
                child: Text(
                  '${tr.user?.name ?? 'User'}: ${tr.displayText}',
                  style: TextStyle(color: tokens.textPrimary, fontSize: 13),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildProofreadPane(
    MoeflowThemeTokens tokens,
    bool isZh,
    bool isAdmin, {
    bool isDesktopLayout = false,
  }) {
    final canProofread = widget.project.isWorking &&
        (widget.project.can(MoeflowPermissions.proofreadTra, isSiteAdmin: isAdmin) ||
            widget.project.can(MoeflowPermissions.checkTra, isSiteAdmin: isAdmin));
    final src = _selectedSource;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (canProofread)
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: _batchApproveAllBestTranslations,
                icon: const Icon(Icons.done_all_rounded, size: 17),
                label: Text(
                  isZh ? '一键全页采纳已有译文' : 'Batch Approve All Translated',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
          const SizedBox(height: 8),
          if (src == null || src.isAuthor)
            Text(
              isZh ? '请选择一条普通标号进行校对。' : 'Select a text marker to proofread.',
              style: TextStyle(color: tokens.textMuted),
            )
          else if (src.allTranslations.isEmpty)
            Text(
              isZh ? '该标号暂无待校对译文。' : 'No candidate translations on this marker yet.',
              style: TextStyle(color: tokens.textMuted),
            )
          else ...[
            if (canProofread) ...[
              _buildQuickPunctuationBar(tokens, isDesktopLayout: isDesktopLayout),
              const SizedBox(height: 8),
            ],
            TextField(
              controller: _proofreadCtrl,
              focusNode: _proofreadFocus,
              enabled: canProofread,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: isZh ? '校对定稿内容' : 'Proofread Final Text',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            for (final tr in src.allTranslations)
              MoeflowPrismCard(
                margin: const EdgeInsets.only(bottom: 8),
                isTypesetCompleted: tr.selected,
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr.user?.name ?? (isZh ? '译者' : 'Translator'),
                            style: TextStyle(
                              color: tokens.textMuted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            tr.content,
                            style: TextStyle(color: tokens.textPrimary, fontSize: 13.5),
                          ),
                          if (tr.proofreadContent.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${isZh ? '校改' : 'PR'}: ${tr.proofreadContent}',
                              style: TextStyle(
                                color: tokens.focusRing,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (canProofread)
                      FilledButton.tonalIcon(
                        onPressed: () =>
                            _saveProofreadAndApprove(tr, selectIt: !tr.selected),
                        icon: Icon(
                          tr.selected
                              ? Icons.check_circle_rounded
                              : Icons.check_circle_outline_rounded,
                          size: 17,
                        ),
                        label: Text(
                          tr.selected
                              ? (isZh ? '已采纳' : 'Approved')
                              : (isZh ? '保存并采纳' : 'Approve'),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildOverviewPane(MoeflowThemeTokens tokens, bool isZh, bool isAdmin) {
    final canRerank =
        widget.project.isWorking && widget.project.can(MoeflowPermissions.addLabel, isSiteAdmin: isAdmin);
    final canDelete =
        widget.project.isWorking && widget.project.can(MoeflowPermissions.deleteLabel, isSiteAdmin: isAdmin);
    final textCount = _textSources.length;

    if (_sources.isEmpty) {
      return Center(
        child: Text(
          isZh ? '当前页暂无任何标号' : 'No markers on this page',
          style: TextStyle(color: tokens.textMuted),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      itemCount: _sources.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, idx) {
        final s = _sources[idx];
        final isSelected = s.id == _selectedSourceId;
        final textIdx = s.isAuthor ? -1 : _textSources.indexWhere((t) => t.id == s.id);
        final summary = s.isAuthor
            ? s.content
            : ((s.bestTranslation?.displayText.isNotEmpty ?? false)
                ? s.bestTranslation!.displayText
                : (isZh ? '（未翻译）' : '(Untranslated)'));

        return MoeflowPrismCard(
          isSelected: isSelected,
          onTap: () => _selectSource(s),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: s.isAuthor
                      ? tokens.authorMarkerColor
                      : s.isOutside
                          ? tokens.outsideMarkerColor
                          : tokens.insideMarkerColor,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  s.isAuthor ? (isZh ? '作者信息' : 'Author') : '#${textIdx + 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: tokens.textPrimary, fontSize: 13),
                ),
              ),
              if (!s.isAuthor) ...[
                if (canRerank) ...[
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: textIdx > 0 ? () => _moveSourceRank(textIdx, -1) : null,
                    icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 19),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed:
                        textIdx < textCount - 1 ? () => _moveSourceRank(textIdx, 1) : null,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 19),
                  ),
                ],
                if (canDelete)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _deleteMarker(s),
                    icon: Icon(Icons.delete_outline_rounded, size: 18, color: tokens.errorColor),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ToolModeChip extends StatelessWidget {
  const _ToolModeChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : tokens.textPrimary,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : tokens.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
