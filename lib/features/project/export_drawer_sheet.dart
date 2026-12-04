import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/moeflow_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../shared/widgets/moeflow_chrome.dart';

class ExportDrawerSheet extends StatefulWidget {
  const ExportDrawerSheet({
    super.key,
    required this.project,
    required this.target,
    this.selectedFileIds,
  });

  final MoeflowProject project;
  final MoeflowTarget target;
  final List<String>? selectedFileIds;

  @override
  State<ExportDrawerSheet> createState() => _ExportDrawerSheetState();
}

class _ExportDrawerSheetState extends State<ExportDrawerSheet> {
  late final TextEditingController _typesetterCtrl;
  bool _onlyFillEmptyTypesetter = true;
  int _exportType = 0; // 0 = ALL (ZIP), 1 = ONLY_TEXT (LabelPlus TXT)

  bool _loadingHistory = true;
  bool _creating = false;
  String? _error;
  List<OutputJob> _outputs = const [];
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _typesetterCtrl = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctrl = MoeflowScope.read(context);
      _typesetterCtrl.text = ctrl.currentUser?.name ?? '';
      _loadOutputs();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _typesetterCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadOutputs() async {
    try {
      final ctrl = MoeflowScope.read(context);
      final items = await ctrl.api.getTargetOutputs(
        projectId: widget.project.id,
        targetId: widget.target.id,
      );
      if (!mounted) return;
      setState(() {
        _outputs = items;
        _loadingHistory = false;
      });
      _syncPolling();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loadingHistory = false;
      });
    }
  }

  void _syncPolling() {
    final anyRunning = _outputs.any((o) => o.isRunning);
    if (anyRunning && (_pollTimer == null || !_pollTimer!.isActive)) {
      _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) => _loadOutputs());
    } else if (!anyRunning) {
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  Future<void> _triggerExport() async {
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final ctrl = MoeflowScope.read(context);
      await ctrl.api.createTargetOutput(
        projectId: widget.project.id,
        targetId: widget.target.id,
        type: _exportType,
        typesetter: _typesetterCtrl.text,
        onlyFillEmptyTypesetter: _onlyFillEmptyTypesetter,
        fileIdsInclude: widget.selectedFileIds,
        includeTypesetterFields: ctrl.isIrohaMod,
      );
      await _loadOutputs();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _openUrl(String rawUrl) async {
    final ctrl = MoeflowScope.read(context);
    final resolved = ctrl.api.resolveUrl(rawUrl);
    final uri = Uri.tryParse(resolved);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isZh
                  ? '导出译制包 · ${widget.target.language.displayName(isZh)}'
                  : 'Export Package · ${widget.target.language.displayName(isZh)}',
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),

            if (widget.project.isWorking) ...[
              // "Mark Typesetter Before Export" Box (Signature irohamod workflow!)
              MoeflowPrismCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (ctrl.isIrohaMod) ...[
                      Text(
                        isZh ? '导出前标记嵌字者' : 'Mark Typesetter Before Export',
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isZh
                            ? '默认填入当前用户名；留空则不修改页稿嵌字署名。若项目含 {嵌字} 作者模板将同步重渲染第 3 组。'
                            : 'Defaults to your username; leave blank to keep existing typesetter credits.',
                        style: TextStyle(color: tokens.textMuted, fontSize: 11.5),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _typesetterCtrl,
                        decoration: InputDecoration(
                          labelText: isZh ? '嵌字负责人（可留空）' : 'Typesetter (optional)',
                          isDense: true,
                          suffixIcon: _typesetterCtrl.text.isNotEmpty
                              ? IconButton(
                                  onPressed: () => setState(() => _typesetterCtrl.clear()),
                                  icon: const Icon(Icons.clear_rounded, size: 17),
                                )
                              : null,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      CheckboxListTile(
                        value: _onlyFillEmptyTypesetter,
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          isZh ? '仅填写尚未标记嵌字者的空白图片' : 'Only fill pages with empty typesetter',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        onChanged: (v) {
                          if (v != null) setState(() => _onlyFillEmptyTypesetter = v);
                        },
                      ),
                      const SizedBox(height: 8),
                    ],
                    SegmentedButton<int>(
                      segments: [
                        ButtonSegment<int>(
                          value: 0,
                          icon: const Icon(Icons.folder_zip_outlined, size: 17),
                          label: Text(isZh ? '全部打包 (ZIP)' : 'Full ZIP'),
                        ),
                        ButtonSegment<int>(
                          value: 1,
                          icon: const Icon(Icons.description_outlined, size: 17),
                          label: Text(isZh ? '仅文本 (LabelPlus)' : 'LabelPlus TXT'),
                        ),
                      ],
                      selected: {_exportType},
                      onSelectionChanged: (sel) => setState(() => _exportType = sel.first),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(_error!, style: TextStyle(color: tokens.errorColor, fontSize: 12.5)),
                    ],
                    const SizedBox(height: 12),
                    MoeflowGradientButton(
                      label: isZh ? '生成导出任务' : 'Start Export',
                      icon: Icons.archive_outlined,
                      isLoading: _creating,
                      expanded: true,
                      onPressed: _triggerExport,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // PS Scripts Quick Links
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _openUrl(ctrl.serverConfig.psScriptDownloadUrl('labelplus')),
                    icon: const Icon(Icons.extension_outlined, size: 16),
                    label: Text(
                      isZh ? 'LabelPlus 脚本' : 'LabelPlus Script',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openUrl(ctrl.serverConfig.psScriptDownloadUrl('llm')),
                    icon: const Icon(Icons.auto_fix_high_outlined, size: 16),
                    label: Text(
                      isZh ? 'LLM 去字脚本' : 'LLM Inpaint Script',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Recent Exports (3 kept, 7-day window)
            Text(
              isZh ? '最近导出记录（保留最近 3 份）' : 'Recent Exports (Last 3)',
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (_loadingHistory)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_outputs.isEmpty)
              Text(
                isZh ? '暂无导出记录' : 'No exports created yet.',
                style: TextStyle(color: tokens.textMuted, fontSize: 13),
              )
            else
              for (final out in _outputs)
                MoeflowPrismCard(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Icon(
                        out.type == 0
                            ? Icons.folder_zip_rounded
                            : Icons.text_snippet_outlined,
                        color: out.isSucceeded
                            ? tokens.successColor
                            : out.isError
                                ? tokens.errorColor
                                : tokens.primaryAccent,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${out.type == 0 ? (isZh ? '全量 ZIP' : 'Full ZIP') : 'LabelPlus TXT'} · ${out.statusLabel(isZh)}',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                              ),
                            ),
                            if (out.createTime.isNotEmpty)
                              Text(
                                out.createTime,
                                style: TextStyle(color: tokens.textMuted, fontSize: 11),
                              ),
                          ],
                        ),
                      ),
                      if (out.isRunning)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else if (out.isSucceeded && out.link != null && out.link!.isNotEmpty) ...[
                        IconButton(
                          tooltip: isZh ? '复制下载链接' : 'Copy download link',
                          onPressed: () {
                            final resolved = ctrl.api.resolveUrl(out.link);
                            Clipboard.setData(ClipboardData(text: resolved));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(isZh ? '已复制下载链接' : 'Download link copied'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 18),
                        ),
                        IconButton(
                          tooltip: isZh ? '分享链接' : 'Share link',
                          onPressed: () => Share.share(ctrl.api.resolveUrl(out.link)),
                          icon: const Icon(Icons.share_outlined, size: 19),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () => _openUrl(out.link!),
                          icon: const Icon(Icons.download_rounded, size: 17),
                          label: Text(isZh ? '下载' : 'Download'),
                        ),
                      ],
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
