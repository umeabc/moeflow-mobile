import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/models/moeflow_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../shared/widgets/moeflow_chrome.dart';

class SocialImportSheet extends StatefulWidget {
  const SocialImportSheet({
    super.key,
    required this.projectId,
  });

  final String projectId;

  @override
  State<SocialImportSheet> createState() => _SocialImportSheetState();
}

class _SocialImportSheetState extends State<SocialImportSheet> {
  final TextEditingController _urlsCtrl = TextEditingController();
  String _source = 'twitter';
  bool _running = false;
  Timer? _pollTimer;

  int _batchTotal = 0;
  int _batchDone = 0;
  int _importedCount = 0;
  int _dupCount = 0;
  final List<String> _logs = [];
  MediaImportTaskStatus? _timelineTask;

  static const List<(String, String, String)> _sources = [
    ('twitter', 'X / Twitter 单帖', 'X / Twitter Post'),
    ('bluesky', 'Bluesky 单帖', 'Bluesky Post'),
    ('pixiv', 'Pixiv 作品', 'Pixiv Artwork'),
    ('external', '图片直链 URL', 'Direct Image URL'),
    ('twitter_user', 'X 用户主页批量抓取', 'X User Timeline'),
    ('bluesky_user', 'Bluesky 用户主页抓取', 'Bluesky User Timeline'),
    ('pixiv_user', 'Pixiv 画师全作品抓取', 'Pixiv Artist Works'),
  ];

  bool get _isUserTimelineMode => _source.endsWith('_user');

  @override
  void dispose() {
    _pollTimer?.cancel();
    _urlsCtrl.dispose();
    super.dispose();
  }

  Future<void> _startImport() async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    final lines = _urlsCtrl.text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .take(50)
        .toList();

    if (lines.isEmpty) return;

    setState(() {
      _running = true;
      _logs.clear();
      _importedCount = 0;
      _dupCount = 0;
      _timelineTask = null;
      _batchTotal = lines.length;
      _batchDone = 0;
    });

    if (_isUserTimelineMode) {
      try {
        final resp = await ctrl.api.importFromUrl(
          projectId: widget.projectId,
          url: lines.first,
          source: _source,
        );
        final taskId = resp['task_id']?.toString() ?? '';
        final total = (resp['total'] as num?)?.toInt() ?? 0;
        if (taskId.isEmpty) {
          setState(() {
            _running = false;
            _logs.add(isZh ? '未获取到后台任务 ID' : 'No background task ID returned');
          });
          return;
        }
        setState(() {
          _timelineTask = MediaImportTaskStatus(
            taskId: taskId,
            total: total,
            done: 0,
            imported: 0,
            duplicated: 0,
            failed: 0,
            finished: false,
          );
        });
        _pollTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) async {
          try {
            final status = await ctrl.api.getMediaImportTaskStatus(taskId);
            if (!mounted) return;
            setState(() {
              _timelineTask = status;
              if (status.finished) {
                _running = false;
                _pollTimer?.cancel();
              }
            });
          } catch (e) {
            if (!mounted) return;
            _pollTimer?.cancel();
            setState(() {
              _running = false;
              _logs.add(e.toString());
            });
          }
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _running = false;
          _logs.add(e.toString());
        });
      }
      return;
    }

    // Post / URL mode: sequential up to 50 lines
    for (final line in lines) {
      if (!mounted) break;
      try {
        final res = await ctrl.api.importFromUrl(
          projectId: widget.projectId,
          url: line,
          source: _source,
        );
        final files = (res['files'] as List?)?.length ?? 0;
        final dups = (res['duplicated'] as List?)?.length ?? 0;
        setState(() {
          _batchDone++;
          _importedCount += files;
          _dupCount += dups;
          _logs.add('✓ $line → +$files${dups > 0 ? ' ($dups dup)' : ''}');
        });
      } catch (e) {
        setState(() {
          _batchDone++;
          _logs.add('✗ $line → $e');
        });
      }
    }
    if (mounted) {
      setState(() => _running = false);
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
              isZh ? '社媒与外链批量导入' : 'Social Media & URL Import',
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _source,
              decoration: InputDecoration(
                labelText: isZh ? '图片来源平台' : 'Import Source',
              ),
              items: [
                for (final s in _sources)
                  DropdownMenuItem(
                    value: s.$1,
                    child: Text(isZh ? s.$2 : s.$3),
                  ),
              ],
              onChanged: _running
                  ? null
                  : (v) {
                      if (v != null) setState(() => _source = v);
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _urlsCtrl,
              enabled: !_running,
              maxLines: _isUserTimelineMode ? 2 : 5,
              decoration: InputDecoration(
                labelText: _isUserTimelineMode
                    ? (isZh ? '输入单个用户/画师主页链接' : 'Single user/artist profile URL')
                    : (isZh ? '每行一条链接（最多 50 行，自动 MD5 去重）' : 'One URL per line (max 50, MD5 dedup)'),
                alignLabelWithHint: true,
              ),
            ),
            if (_timelineTask != null) ...[
              const SizedBox(height: 14),
              LinearProgressIndicator(value: _timelineTask!.progress),
              const SizedBox(height: 6),
              Text(
                isZh
                    ? '进度 ${_timelineTask!.done}/${_timelineTask!.total} · 导入 ${_timelineTask!.imported} · 重复跳过 ${_timelineTask!.duplicated} · 失败 ${_timelineTask!.failed}'
                    : 'Progress ${_timelineTask!.done}/${_timelineTask!.total} · Imported ${_timelineTask!.imported} · Dup ${_timelineTask!.duplicated} · Failed ${_timelineTask!.failed}',
                style: TextStyle(color: tokens.textSecondary, fontSize: 12.5),
              ),
            ] else if (_batchTotal > 0) ...[
              const SizedBox(height: 14),
              LinearProgressIndicator(
                value: _batchTotal > 0 ? _batchDone / _batchTotal : 0,
              ),
              const SizedBox(height: 6),
              Text(
                isZh
                    ? '已处理 $_batchDone/$_batchTotal · 成功导入 $_importedCount 张 · 重复跳过 $_dupCount 张'
                    : 'Processed $_batchDone/$_batchTotal · Imported $_importedCount · Skipped $_dupCount dups',
                style: TextStyle(color: tokens.textSecondary, fontSize: 12.5),
              ),
            ],
            if (_logs.isNotEmpty) ...[
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 130),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: tokens.elevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: tokens.border),
                  ),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _logs.length,
                    itemBuilder: (_, i) => Text(
                      _logs[i],
                      style: TextStyle(color: tokens.textSecondary, fontSize: 11.5),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text(isZh ? '关闭并刷新列表' : 'Close & Refresh'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MoeflowGradientButton(
                    label: isZh ? '开始导入' : 'Start Import',
                    icon: Icons.cloud_download_outlined,
                    isLoading: _running,
                    onPressed: _startImport,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
