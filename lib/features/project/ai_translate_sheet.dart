import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/moeflow_models.dart';
import '../../core/network/ai_translate_service.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../shared/widgets/moeflow_chrome.dart';

class AiTranslateSheet extends StatefulWidget {
  const AiTranslateSheet({
    super.key,
    required this.files,
    required this.target,
  });

  final List<MoeflowFile> files;
  final MoeflowTarget target;

  @override
  State<AiTranslateSheet> createState() => _AiTranslateSheetState();
}

class _AiTranslateSheetState extends State<AiTranslateSheet> {
  final TextEditingController _modelCtrl = TextEditingController();
  final TextEditingController _baseUrlCtrl = TextEditingController();
  final TextEditingController _apiKeyCtrl = TextEditingController();
  final TextEditingController _extraPromptCtrl = TextEditingController();

  List<LlmPresetConfig> _presets = LlmPresetConfig.builtinFallbacks;
  int _selectedPresetIdx = 0;
  late AiTranslateMode _mode;

  bool _running = false;
  CancelToken? _cancelToken;
  final List<AiFileTranslateOutcome> _outcomes = [];

  @override
  void initState() {
    super.initState();
    final allHaveLabels =
        widget.files.isNotEmpty && widget.files.every((f) => f.sourceCount > 0);
    _mode = allHaveLabels ? AiTranslateMode.translateOnly : AiTranslateMode.all;

    WidgetsBinding.instance.addPostFrameCallback((_) => _initPresets());
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    _modelCtrl.dispose();
    _baseUrlCtrl.dispose();
    _apiKeyCtrl.dispose();
    _extraPromptCtrl.dispose();
    super.dispose();
  }

  Future<void> _initPresets() async {
    final ctrl = MoeflowScope.read(context);
    var loaded = LlmPresetConfig.builtinFallbacks;
    try {
      loaded = await ctrl.api.getSiteLlmPresets();
    } catch (_) {}
    if (!mounted) return;
    final saved = ctrl.savedLlmConfig ?? loaded.first;
    setState(() {
      _presets = loaded;
      _applyConfigToFields(saved);
    });
  }

  void _applyConfigToFields(LlmPresetConfig conf) {
    _modelCtrl.text = conf.model;
    _baseUrlCtrl.text = conf.baseUrl;
    _apiKeyCtrl.text = conf.apiKey;
    _extraPromptCtrl.text = conf.extraPrompt;
  }

  LlmPresetConfig _currentConfig() {
    final basePreset =
        _selectedPresetIdx >= 0 && _selectedPresetIdx < _presets.length
            ? _presets[_selectedPresetIdx]
            : LlmPresetConfig.builtinFallbacks.first;
    return basePreset.copyWith(
      model: _modelCtrl.text.trim(),
      baseUrl: _baseUrlCtrl.text.trim(),
      apiKey: _apiKeyCtrl.text.trim(),
      extraPrompt: _extraPromptCtrl.text.trim(),
    );
  }

  Future<void> _startBatch() async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    final conf = _currentConfig();
    if (!conf.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh ? '请完整填写模型名称、Base URL 和 API Key' : 'Please provide Model, Base URL, and API Key',
          ),
        ),
      );
      return;
    }

    await ctrl.saveLlmConfig(conf);
    final token = CancelToken();
    setState(() {
      _running = true;
      _cancelToken = token;
      _outcomes.clear();
    });

    final myName = ctrl.currentUser?.name ?? '';
    for (final f in widget.files) {
      if (!mounted || token.isCancelled) break;
      try {
        final outcome = await ctrl.aiService.translateSingleFile(
          apiClient: ctrl.api,
          file: f,
          target: widget.target,
          llmConfig: conf,
          mode: _mode,
          currentUserName: myName,
          isZh: isZh,
          cancelToken: token,
        );
        if (!mounted) break;
        setState(() => _outcomes.add(outcome));
      } catch (e) {
        if (!mounted) break;
        setState(() {
          _outcomes.add(
            AiFileTranslateOutcome(
              file: f,
              succeeded: false,
              skipped: false,
              message: e.toString(),
            ),
          );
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
    final activePreset = _selectedPresetIdx >= 0 && _selectedPresetIdx < _presets.length
        ? _presets[_selectedPresetIdx]
        : null;
    final hideCredentials = activePreset?.useAdminKey == true &&
        _apiKeyCtrl.text.trim().isNotEmpty &&
        _baseUrlCtrl.text.trim().isNotEmpty;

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
                  ? 'AI 一键视觉机翻 (${widget.files.length} 张)'
                  : 'AI Vision Translate (${widget.files.length} pages)',
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),

            // 3 Modes Selector
            DropdownButtonFormField<AiTranslateMode>(
              initialValue: _mode,
              decoration: InputDecoration(
                labelText: isZh ? '机翻模式' : 'Translation Mode',
              ),
              items: [
                for (final m in AiTranslateMode.values)
                  DropdownMenuItem(value: m, child: Text(m.label(isZh))),
              ],
              onChanged: _running
                  ? null
                  : (v) {
                      if (v != null) setState(() => _mode = v);
                    },
            ),
            const SizedBox(height: 12),

            // Site LLM Presets Chips
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (int i = 0; i < _presets.length; i++)
                  ChoiceChip(
                    label: Text(
                      '${_presets[i].provider} · ${_presets[i].model}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    selected: _selectedPresetIdx == i,
                    onSelected: _running
                        ? null
                        : (_) {
                            setState(() {
                              _selectedPresetIdx = i;
                              _applyConfigToFields(_presets[i]);
                            });
                          },
                  ),
              ],
            ),
            const SizedBox(height: 12),

            TextField(
              controller: _modelCtrl,
              enabled: !_running,
              decoration: InputDecoration(
                labelText: isZh ? '视觉模型名称 (Model)' : 'Vision Model ID',
                isDense: true,
              ),
            ),
            if (!hideCredentials) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _baseUrlCtrl,
                enabled: !_running,
                decoration: const InputDecoration(
                  labelText: 'OpenAI-Compatible Base URL',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _apiKeyCtrl,
                enabled: !_running,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'API Key',
                  isDense: true,
                ),
              ),
            ] else ...[
              const SizedBox(height: 8),
              Text(
                isZh ? '✓ 已启用站点管理员预设密钥' : '✓ Using site-configured preset API key',
                style: TextStyle(color: tokens.successColor, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _extraPromptCtrl,
              enabled: !_running,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: isZh ? '补充术语/角色提示词（可选）' : 'Extra glossary / character prompt (optional)',
                isDense: true,
              ),
            ),

            if (_outcomes.isNotEmpty || _running) ...[
              const SizedBox(height: 14),
              LinearProgressIndicator(
                value: widget.files.isNotEmpty ? _outcomes.length / widget.files.length : 0,
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 150),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _outcomes.length,
                  itemBuilder: (_, i) {
                    final o = _outcomes[i];
                    final color = o.succeeded
                        ? tokens.successColor
                        : o.skipped
                            ? tokens.warningColor
                            : tokens.errorColor;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Text(
                        '• ${o.file.name}: ${o.message}',
                        style: TextStyle(color: color, fontSize: 12),
                      ),
                    );
                  },
                ),
              ),
            ],

            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      _cancelToken?.cancel();
                      Navigator.of(context).pop(_outcomes.any((o) => o.succeeded));
                    },
                    child: Text(_running ? (isZh ? '停止' : 'Cancel') : (isZh ? '完成' : 'Done')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MoeflowGradientButton(
                    label: isZh ? '开始机翻' : 'Start AI Translate',
                    icon: Icons.auto_awesome_rounded,
                    isLoading: _running,
                    onPressed: _startBatch,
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
