import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/models/moeflow_models.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../shared/widgets/moeflow_chrome.dart';
import '../project/project_detail_screen.dart';

class GlobalSearchTab extends StatefulWidget {
  const GlobalSearchTab({super.key});

  @override
  State<GlobalSearchTab> createState() => _GlobalSearchTabState();
}

class _GlobalSearchTabState extends State<GlobalSearchTab> {
  final TextEditingController _queryCtrl = TextEditingController();
  Timer? _debounce;
  bool _searching = false;
  String? _error;
  List<FileSearchHit> _hits = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _queryCtrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _hits = const [];
        _error = null;
        _searching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _runSearch(value));
  }

  Future<void> _runSearch(String raw) async {
    final keyword = raw.trim();
    if (keyword.isEmpty) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final ctrl = MoeflowScope.read(context);
      final results = await ctrl.api.searchFilesAcrossTeams(keyword);
      if (!mounted) return;
      setState(() => _hits = results);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;

    if (!ctrl.isIrohaMod) {
      return Scaffold(
        appBar: AppBar(
          title: Text(isZh ? '跨团队文件检索' : 'Cross-Team File Search'),
        ),
        body: MoeflowEmptyOrErrorView(
          icon: Icons.travel_explore_rounded,
          title: isZh ? '原版 MoeFlow 暂不支持跨团队检索' : 'Not Supported on Original MoeFlow',
          message: isZh
              ? '当前服务器为原版 MoeFlow，全局跨团队文件搜索为 irohamod 扩展功能；请在「团队」页进入具体项目查看页稿。'
              : 'Global cross-team file search requires an irohamod server. Please open a team and project under Teams.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(isZh ? '跨团队文件检索' : 'Cross-Team File Search'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              controller: _queryCtrl,
              onChanged: _onQueryChanged,
              onSubmitted: _runSearch,
              decoration: InputDecoration(
                hintText: isZh ? '输入页稿文件名关键字（跨全部已加入团队）…' : 'Search filenames across all joined teams…',
                prefixIcon: const Icon(Icons.manage_search_rounded),
                suffixIcon: _queryCtrl.text.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          _queryCtrl.clear();
                          _onQueryChanged('');
                        },
                        icon: const Icon(Icons.clear_rounded, size: 18),
                      )
                    : null,
              ),
            ),
          ),
          Expanded(
            child: _searching
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? MoeflowEmptyOrErrorView(
                        icon: Icons.error_outline_rounded,
                        title: isZh ? '检索失败' : 'Search failed',
                        message: _error,
                        isError: true,
                      )
                    : _queryCtrl.text.trim().isEmpty
                        ? MoeflowEmptyOrErrorView(
                            icon: Icons.travel_explore_rounded,
                            title: isZh ? '跨团队快速定位页稿' : 'Find Manga Pages Anywhere',
                            message: isZh
                                ? '输入文件名（如 001、cover、原作者贴号）即可检索所属团队、项目集与项目面包屑。'
                                : 'Type any filename fragment to locate matching pages with full team › set › project breadcrumbs.',
                          )
                        : _hits.isEmpty
                            ? MoeflowEmptyOrErrorView(
                                icon: Icons.search_off_rounded,
                                title: isZh ? '未找到匹配文件' : 'No matching files found',
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                                itemCount: _hits.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: (context, index) {
                                  final hit = _hits[index];
                                  final setLabel = hit.projectSetName == 'default'
                                      ? (isZh ? '未分类项目' : 'Uncategorized')
                                      : hit.projectSetName;
                                  return MoeflowPrismCard(
                                    padding: const EdgeInsets.all(14),
                                    onTap: hit.canAccess
                                        ? () {
                                            Navigator.of(context).push(
                                              MaterialPageRoute<void>(
                                                builder: (_) => ProjectDetailScreen(
                                                  projectId: hit.projectId,
                                                  initialHighlightFileName: hit.name,
                                                ),
                                              ),
                                            );
                                          }
                                        : null,
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.image_outlined,
                                          color: hit.canAccess
                                              ? tokens.primaryAccent
                                              : tokens.textMuted,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                hit.name,
                                                style: TextStyle(
                                                  color: tokens.textPrimary,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '${hit.teamName} › $setLabel › ${hit.projectName}',
                                                style: TextStyle(
                                                  color: tokens.textSecondary,
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (!hit.canAccess)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: tokens.componentMuted,
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              isZh ? '未加入项目' : 'Not joined',
                                              style: TextStyle(
                                                color: tokens.textMuted,
                                                fontSize: 11,
                                              ),
                                            ),
                                          )
                                        else
                                          Icon(
                                            Icons.chevron_right_rounded,
                                            color: tokens.textMuted,
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              ),
          ),
        ],
      ),
    );
  }
}
