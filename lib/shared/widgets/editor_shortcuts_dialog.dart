import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/editor_shortcuts.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';

/// Modal dialog for viewing, customizing, and resetting PC editor keyboard shortcuts.
class EditorShortcutsDialog extends StatelessWidget {
  const EditorShortcutsDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const EditorShortcutsDialog(),
    );
  }

  Future<void> _captureBinding(
    BuildContext context,
    MoeflowAppController ctrl,
    EditorShortcutAction action,
  ) async {
    final isZh = ctrl.isZh;
    final current = ctrl.editorShortcuts.bindingFor(action);
    final captured = await showDialog<EditorShortcutBinding>(
      context: context,
      builder: (_) => _ShortcutCaptureDialog(
        action: action,
        initialBinding: current,
        isZh: isZh,
      ),
    );
    if (captured == null || !context.mounted) return;

    final conflict = ctrl.editorShortcuts.findConflict(action, captured);
    if (conflict != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isZh
                ? '该快捷键已被「${conflict.label(true)}」占用，请先更换或选择其他组合。'
                : 'Shortcut already assigned to "${conflict.label(false)}".',
          ),
        ),
      );
      return;
    }

    await ctrl.updateEditorShortcut(action, captured);
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = ctrl.isZh;
    final config = ctrl.editorShortcuts;

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.keyboard_alt_outlined, color: tokens.primaryAccent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(isZh ? 'PC 编辑器快捷键设置' : 'PC Editor Shortcuts'),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isZh
                    ? '点击右侧按钮即可重新录制快捷键，支持 Ctrl / Alt / Shift 组合以及 Tab / 方向键 / 功能键。'
                    : 'Click Edit to record a new key combination (supports Ctrl / Alt / Shift modifiers, Tab, Arrows, or Function keys).',
                style: TextStyle(color: tokens.textSecondary, fontSize: 12.5, height: 1.4),
              ),
              const SizedBox(height: 12),
              for (final action in EditorShortcutAction.values) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: tokens.elevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: tokens.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          action.label(isZh),
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: tokens.surface,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: tokens.borderStrong),
                        ),
                        child: Text(
                          config.bindingFor(action).displayLabel,
                          key: Key('shortcut_badge_${action.storageKey}'),
                          style: TextStyle(
                            color: tokens.primaryAccent,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        key: Key('edit_shortcut_${action.storageKey}'),
                        onPressed: () => _captureBinding(context, ctrl, action),
                        child: Text(isZh ? '修改' : 'Edit'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          key: const Key('reset_all_shortcuts_btn'),
          onPressed: () => ctrl.resetEditorShortcuts(),
          icon: const Icon(Icons.restart_alt_rounded, size: 18),
          label: Text(isZh ? '恢复默认' : 'Reset Defaults'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isZh ? '完成' : 'Done'),
        ),
      ],
    );
  }
}

class _ShortcutCaptureDialog extends StatefulWidget {
  const _ShortcutCaptureDialog({
    required this.action,
    required this.initialBinding,
    required this.isZh,
  });

  final EditorShortcutAction action;
  final EditorShortcutBinding initialBinding;
  final bool isZh;

  @override
  State<_ShortcutCaptureDialog> createState() => _ShortcutCaptureDialogState();
}

class _ShortcutCaptureDialogState extends State<_ShortcutCaptureDialog> {
  final FocusNode _focusNode = FocusNode();
  late EditorShortcutBinding _pendingBinding;
  String? _validationHint;

  @override
  void initState() {
    super.initState();
    _pendingBinding = widget.initialBinding;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleCaptureKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.handled;
    }
    final key = event.logicalKey;
    if (EditorShortcutBinding.isModifierKey(key)) {
      return KeyEventResult.handled;
    }

    final kb = HardwareKeyboard.instance;
    final ctrl = kb.isControlPressed;
    final shift = kb.isShiftPressed;
    final alt = kb.isAltPressed;
    final meta = kb.isMetaPressed;

    if (key == LogicalKeyboardKey.escape && !ctrl && !shift && !alt && !meta) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }

    if (!ctrl &&
        !alt &&
        !meta &&
        !EditorShortcutBinding.isAllowedUnmodifiedKey(key)) {
      setState(() {
        _validationHint = widget.isZh
            ? '请配合 Ctrl / Alt 使用，或直接按 Tab / 方向键 / F1–F12 功能键（避免影响正常打字）。'
            : 'Include Ctrl or Alt, or use Tab / Arrow / Function keys so typing isn\'t blocked.';
      });
      return KeyEventResult.handled;
    }

    setState(() {
      _validationHint = null;
      _pendingBinding = EditorShortcutBinding(
        keyId: key.keyId,
        control: ctrl,
        shift: shift,
        alt: alt,
        meta: meta,
      );
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = widget.isZh;

    return Focus(
      key: const Key('shortcut_capture_focus'),
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleCaptureKey,
      child: AlertDialog(
        title: Text(widget.action.label(isZh)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isZh
                  ? '请直接按下新的快捷键组合（按 Esc 取消）：'
                  : 'Press the new key combination now (Esc to cancel):',
              style: TextStyle(color: tokens.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              decoration: BoxDecoration(
                color: tokens.componentSelected,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tokens.focusRing, width: 1.5),
              ),
              alignment: Alignment.center,
              child: Text(
                _pendingBinding.displayLabel,
                key: const Key('shortcut_capture_preview'),
                style: TextStyle(
                  color: tokens.primaryAccent,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (_validationHint != null) ...[
              const SizedBox(height: 10),
              Text(
                _validationHint!,
                style: TextStyle(color: tokens.errorColor, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(isZh ? '取消' : 'Cancel'),
          ),
          FilledButton(
            key: const Key('shortcut_capture_confirm_btn'),
            onPressed: () => Navigator.of(context).pop(_pendingBinding),
            child: Text(isZh ? '保存快捷键' : 'Save'),
          ),
        ],
      ),
    );
  }
}
