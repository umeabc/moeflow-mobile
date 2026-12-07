import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/moeflow_models.dart';
import '../../core/network/ai_translate_service.dart';
import '../../core/network/pc_agent_translator.dart';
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
  final TextEditingController _cliCommandCtrl = TextEditingController();

  List<LlmPresetConfig> _presets = LlmPresetConfig.builtinFallbacks;
  int _selectedPresetIdx = 0;
  AiTranslateBackend _backend = AiTranslateBackend.openaiApi;
  late AiTranslateMode _mode;

  bool _checkingCli = false;
  String? _resolvedCliPath;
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
    _cliCommandCtrl.dispose();
    super.dispose();
  }

  bool _isPcClientLayout(BuildContext context) {
    if (!PcAgentTranslator.isPcSupportedPlatform) return false;
    final size = MediaQuery.sizeOf(context);
    return size.width >= 760 && size.width > size.height;
  }

  Future<void> _probeLocalAgentCli() async {
    if (!PcAgentTranslator.isPcSupportedPlatform || _backend == AiTranslateBackend.openaiApi) {
      return;
    }
    final targetBackend = _backend;
    final customCmd = _cliCommandCtrl.text;
    setState(() => _checkingCli = true);
    final resolved = await PcAgentTranslator.resolveExecutable(
      targetBackend,
      customCommand: customCmd,
    );
    if (!mounted || _backend != targetBackend) return;
    setState(() {
      _checkingCli = false;
      _resolvedCliPath = resolved;
    });
  }

  Future<void> _initPresets() async {
    final ctrl = MoeflowScope.read(context);
    final allowPcAgents = _isPcClientLayout(context);
    var loaded = LlmPresetConfig.builtinFallbacks;
    try {
      loaded = await ctrl.api.getSiteLlmPresets();
    } catch (_) {}
    if (!mounted) return;
    final saved = ctrl.savedLlmConfig ?? loaded.first;
    setState(() {
      _presets = loaded;
      _backend = allowPcAgents ? saved.backend : AiTranslateBackend.openaiApi;
      _applyConfigToFields(saved, keepBackend: allowPcAgents);
    });
    if (allowPcAgents && _backend != AiTranslateBackend.openaiApi) {
      await _probeLocalAgentCli();
    }
  }

  void _applyConfigToFields(LlmPresetConfig conf, {bool keepBackend = true}) {
    _modelCtrl.text = conf.model;
    _baseUrlCtrl.text = conf.baseUrl;
    _apiKeyCtrl.text = conf.apiKey;
    _extraPromptCtrl.text = conf.extraPrompt;
    _cliCommandCtrl.text = conf.cliCommand;
    if (!keepBackend) {
      _backend = AiTranslateBackend.openaiApi;
    }
  }

  LlmPresetConfig _currentConfig({required bool isPcClient}) {
    final effectiveBackend =
        isPcClient ? _backend : AiTranslateBackend.openaiApi;
    final basePreset =
        _selectedPresetIdx >= 0 && _selectedPresetIdx < _presets.length
            ? _presets[_selectedPresetIdx]
            : LlmPresetConfig.builtinFallbacks.first;
    return basePreset.copyWith(
      model: _modelCtrl.text.trim(),
      baseUrl: _baseUrlCtrl.text.trim(),
      apiKey: _apiKeyCtrl.text.trim(),
      extraPrompt: _extraPromptCtrl.text.trim(),
      backend: effectiveBackend,
      cliCommand: effectiveBackend == AiTranslateBackend.openaiApi
          ? ''
          : _cliCommandCtrl.text.trim(),
    );
  }

  Future<void> _startBatch() async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    final isPcClient = _isPcClientLayout(context);
    final conf = _currentConfig(isPcClient: isPcClient);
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
    final isPcClient = _isPcClientLayout(context);
    final effectiveBackend = isPcClient ? _backend : AiTranslateBackend.openaiApi;
    final isLocalAgent = effectiveBackend != AiTranslateBackend.openaiApi;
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

            if (isPcClient) ...[
              Text(
                isZh ? '执行引擎 (仅 PC)' : 'Translation Engine (PC Only)',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final b in AiTranslateBackend.values)
                    ChoiceChip(
                      key: Key('ai_backend_${b.name}'),
                      label: Text(
                        b.shortLabel(isZh),
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: effectiveBackend == b,
                      onSelected: _running
                          ? null
                          : (_) {
                              setState(() {
                                _backend = b;
                                _resolvedCliPath = null;
                                if (b != AiTranslateBackend.openaiApi &&
                                    _selectedPresetIdx >= 0 &&
                                    _selectedPresetIdx < _presets.length &&
                                    _modelCtrl.text.trim() ==
                                        _presets[_selectedPresetIdx].model) {
                                  // Clear HTTP preset model so local agent uses its own default unless overridden
                                  _modelCtrl.clear();
                                }
                              });
                              if (b != AiTranslateBackend.openaiApi) {
                                _probeLocalAgentCli();
                              }
                            },
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            if (!isLocalAgent) ...[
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
                                _applyConfigToFields(_presets[i], keepBackend: true);
                              });
                            },
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ] else ...[
              Container(
                key: const Key('pc_agent_status_banner'),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: (_resolvedCliPath != null && _resolvedCliPath!.isNotEmpty)
                      ? tokens.typesetDoneSurface
                      : tokens.elevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (_resolvedCliPath != null && _resolvedCliPath!.isNotEmpty)
                        ? tokens.typesetDoneBorder
                        : tokens.border,
                  ),
                ),
                child: Row(
                  children: [
                    if (_checkingCli)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      Icon(
                        _resolvedCliPath != null
                            ? Icons.terminal_rounded
                            : Icons.warning_amber_rounded,
                        size: 16,
                        color: _resolvedCliPath != null
                            ? tokens.successColor
                            : tokens.warningColor,
                      ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _checkingCli
                            ? (isZh ? '正在检测本地 CLI…' : 'Detecting local CLI…')
                            : _resolvedCliPath != null
                                ? (isZh
                                    ? '已检测到：$_resolvedCliPath'
                                    : 'Detected: $_resolvedCliPath')
                                : (isZh
                                    ? '未自动检测到 ${effectiveBackend.defaultCommandHint()}，请在下方填写可执行路径或命令'
                                    : '${effectiveBackend.defaultCommandHint()} not found in PATH — enter executable path below'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: tokens.textPrimary, fontSize: 12),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: isZh ? '重新检测' : 'Re-detect',
                      onPressed: _running ? null : _probeLocalAgentCli,
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('ai_cli_command_input'),
                controller: _cliCommandCtrl,
                enabled: !_running,
                decoration: InputDecoration(
                  labelText: isZh
                      ? '可执行命令 / 路径（留空自动查找 ${effectiveBackend.defaultCommandHint()}）'
                      : 'CLI Executable / Path (blank = auto ${effectiveBackend.defaultCommandHint()})',
                  hintText: effectiveBackend == AiTranslateBackend.agyAcp
                      ? 'agy (or C:\\...\\agy.exe)'
                      : effectiveBackend == AiTranslateBackend.dshCli
                          ? 'dsh (or dsh-acp)'
                          : 'codex',
                  isDense: true,
                ),
                onSubmitted: (_) => _probeLocalAgentCli(),
              ),
              const SizedBox(height: 10),
            ],

            TextField(
              controller: _modelCtrl,
              enabled: !_running,
              decoration: InputDecoration(
                labelText: isLocalAgent
                    ? (isZh ? '指定模型（可选，留空使用默认）' : 'Model Override (optional)')
                    : (isZh ? '视觉模型名称 (Model)' : 'Vision Model ID'),
                isDense: true,
              ),
            ),
            if (!isLocalAgent && !hideCredentials) ...[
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
            ] else if (!isLocalAgent) ...[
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
