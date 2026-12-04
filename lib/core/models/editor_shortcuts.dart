import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Configurable PC editor shortcut actions.
enum EditorShortcutAction {
  nextMarker,
  prevMarker,
  prevPage,
  nextPage,
  altPrevMarker,
  altNextMarker,
  zoomIn,
  zoomOut,
  resetZoom,
  minimizeToTray,
}

extension EditorShortcutActionExt on EditorShortcutAction {
  String get storageKey => switch (this) {
        EditorShortcutAction.nextMarker => 'next_marker',
        EditorShortcutAction.prevMarker => 'prev_marker',
        EditorShortcutAction.prevPage => 'prev_page',
        EditorShortcutAction.nextPage => 'next_page',
        EditorShortcutAction.altPrevMarker => 'alt_prev_marker',
        EditorShortcutAction.altNextMarker => 'alt_next_marker',
        EditorShortcutAction.zoomIn => 'zoom_in',
        EditorShortcutAction.zoomOut => 'zoom_out',
        EditorShortcutAction.resetZoom => 'reset_zoom',
        EditorShortcutAction.minimizeToTray => 'minimize_to_tray',
      };

  String label(bool isZh) => switch (this) {
        EditorShortcutAction.nextMarker =>
          isZh ? '下一个标号 / 切换 (Next Tab)' : 'Next Marker / Tab',
        EditorShortcutAction.prevMarker =>
          isZh ? '上一个标号 / 逆向 (Prev Tab)' : 'Previous Marker / Prev Tab',
        EditorShortcutAction.prevPage => isZh ? '上一页' : 'Previous Page',
        EditorShortcutAction.nextPage => isZh ? '下一页' : 'Next Page',
        EditorShortcutAction.altPrevMarker =>
          isZh ? '上一条标号（备用快捷键）' : 'Previous Marker (Alt)',
        EditorShortcutAction.altNextMarker =>
          isZh ? '下一条标号（备用快捷键）' : 'Next Marker (Alt)',
        EditorShortcutAction.zoomIn => isZh ? '放大画布' : 'Zoom In Canvas',
        EditorShortcutAction.zoomOut => isZh ? '缩小画布' : 'Zoom Out Canvas',
        EditorShortcutAction.resetZoom => isZh ? '重置画布缩放' : 'Reset Canvas Zoom',
        EditorShortcutAction.minimizeToTray =>
          isZh ? '最小化到系统托盘（PC）' : 'Minimize to System Tray (PC)',
      };
}

/// Serialisable key binding supporting modifier flags + logical key ID.
class EditorShortcutBinding {
  const EditorShortcutBinding({
    required this.keyId,
    this.control = false,
    this.shift = false,
    this.alt = false,
    this.meta = false,
  });

  final int keyId;
  final bool control;
  final bool shift;
  final bool alt;
  final bool meta;

  LogicalKeyboardKey get logicalKey => LogicalKeyboardKey(keyId);

  bool get isTabKey => keyId == LogicalKeyboardKey.tab.keyId;

  SingleActivator toSingleActivator() {
    return SingleActivator(
      logicalKey,
      control: control,
      shift: shift,
      alt: alt,
      meta: meta,
    );
  }

  bool matchesKeyEvent(KeyEvent event) {
    if (event.logicalKey.keyId != keyId) return false;
    final kb = HardwareKeyboard.instance;
    return kb.isControlPressed == control &&
        kb.isShiftPressed == shift &&
        kb.isAltPressed == alt &&
        kb.isMetaPressed == meta;
  }

  bool sameCombo(EditorShortcutBinding other) {
    return keyId == other.keyId &&
        control == other.control &&
        shift == other.shift &&
        alt == other.alt &&
        meta == other.meta;
  }

  String get displayLabel {
    final parts = <String>[
      if (control) 'Ctrl',
      if (alt) 'Alt',
      if (meta) 'Meta',
      if (shift) 'Shift',
      _formatKeyName(logicalKey),
    ];
    return parts.join('+');
  }

  Map<String, dynamic> toJson() => {
        'key_id': keyId,
        'control': control,
        'shift': shift,
        'alt': alt,
        'meta': meta,
      };

  factory EditorShortcutBinding.fromJson(Map<String, dynamic> json) {
    final keyId = (json['key_id'] as num?)?.toInt();
    if (keyId == null || keyId == 0) {
      throw const FormatException('Missing key_id');
    }
    return EditorShortcutBinding(
      keyId: keyId,
      control: json['control'] == true,
      shift: json['shift'] == true,
      alt: json['alt'] == true,
      meta: json['meta'] == true,
    );
  }

  /// Keys allowed without `Ctrl`/`Alt`/`Meta` modifiers so plain typing in
  /// translation boxes never collides with editor shortcuts.
  static bool isAllowedUnmodifiedKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.tab ||
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.pageUp ||
        key == LogicalKeyboardKey.pageDown ||
        key == LogicalKeyboardKey.home ||
        key == LogicalKeyboardKey.end ||
        key == LogicalKeyboardKey.insert ||
        key == LogicalKeyboardKey.f1 ||
        key == LogicalKeyboardKey.f2 ||
        key == LogicalKeyboardKey.f3 ||
        key == LogicalKeyboardKey.f4 ||
        key == LogicalKeyboardKey.f5 ||
        key == LogicalKeyboardKey.f6 ||
        key == LogicalKeyboardKey.f7 ||
        key == LogicalKeyboardKey.f8 ||
        key == LogicalKeyboardKey.f9 ||
        key == LogicalKeyboardKey.f10 ||
        key == LogicalKeyboardKey.f11 ||
        key == LogicalKeyboardKey.f12;
  }

  static bool isModifierKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.control ||
        key == LogicalKeyboardKey.controlLeft ||
        key == LogicalKeyboardKey.controlRight ||
        key == LogicalKeyboardKey.shift ||
        key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight ||
        key == LogicalKeyboardKey.alt ||
        key == LogicalKeyboardKey.altLeft ||
        key == LogicalKeyboardKey.altRight ||
        key == LogicalKeyboardKey.meta ||
        key == LogicalKeyboardKey.metaLeft ||
        key == LogicalKeyboardKey.metaRight;
  }

  static String _formatKeyName(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.tab) return 'Tab';
    if (key == LogicalKeyboardKey.arrowLeft) return '←';
    if (key == LogicalKeyboardKey.arrowRight) return '→';
    if (key == LogicalKeyboardKey.arrowUp) return '↑';
    if (key == LogicalKeyboardKey.arrowDown) return '↓';
    if (key == LogicalKeyboardKey.equal) return '=';
    if (key == LogicalKeyboardKey.minus) return '-';
    if (key == LogicalKeyboardKey.pageUp) return 'PgUp';
    if (key == LogicalKeyboardKey.pageDown) return 'PgDn';
    if (key == LogicalKeyboardKey.space) return 'Space';
    final known = LogicalKeyboardKey.findKeyByKeyId(key.keyId);
    final label = (known?.keyLabel ?? key.keyLabel).trim();
    if (label.isEmpty) {
      return known?.debugName ?? 'Key(${key.keyId})';
    }
    return label.length == 1 ? label.toUpperCase() : label;
  }
}

/// Complete map of PC editor shortcuts with built-in defaults & JSON persistence.
class EditorShortcutsConfig {
  const EditorShortcutsConfig({
    required this.bindings,
  });

  static final Map<EditorShortcutAction, EditorShortcutBinding> defaultBindings = {
    EditorShortcutAction.nextMarker: EditorShortcutBinding(
      keyId: LogicalKeyboardKey.tab.keyId,
    ),
    EditorShortcutAction.prevMarker: EditorShortcutBinding(
      keyId: LogicalKeyboardKey.tab.keyId,
      shift: true,
    ),
    EditorShortcutAction.prevPage: EditorShortcutBinding(
      keyId: LogicalKeyboardKey.arrowLeft.keyId,
      control: true,
    ),
    EditorShortcutAction.nextPage: EditorShortcutBinding(
      keyId: LogicalKeyboardKey.arrowRight.keyId,
      control: true,
    ),
    EditorShortcutAction.altPrevMarker: EditorShortcutBinding(
      keyId: LogicalKeyboardKey.arrowUp.keyId,
      alt: true,
    ),
    EditorShortcutAction.altNextMarker: EditorShortcutBinding(
      keyId: LogicalKeyboardKey.arrowDown.keyId,
      alt: true,
    ),
    EditorShortcutAction.zoomIn: EditorShortcutBinding(
      keyId: LogicalKeyboardKey.equal.keyId,
      control: true,
    ),
    EditorShortcutAction.zoomOut: EditorShortcutBinding(
      keyId: LogicalKeyboardKey.minus.keyId,
      control: true,
    ),
    EditorShortcutAction.resetZoom: EditorShortcutBinding(
      keyId: LogicalKeyboardKey.digit0.keyId,
      control: true,
    ),
    EditorShortcutAction.minimizeToTray: EditorShortcutBinding(
      keyId: LogicalKeyboardKey.keyM.keyId,
      control: true,
      shift: true,
    ),
  };

  static final EditorShortcutsConfig defaults = EditorShortcutsConfig(
    bindings: Map<EditorShortcutAction, EditorShortcutBinding>.unmodifiable(defaultBindings),
  );

  final Map<EditorShortcutAction, EditorShortcutBinding> bindings;

  EditorShortcutBinding bindingFor(EditorShortcutAction action) =>
      bindings[action] ?? defaultBindings[action]!;

  EditorShortcutsConfig copyWithBinding(
    EditorShortcutAction action,
    EditorShortcutBinding binding,
  ) {
    final next = Map<EditorShortcutAction, EditorShortcutBinding>.from(bindings);
    next[action] = binding;
    return EditorShortcutsConfig(bindings: Map.unmodifiable(next));
  }

  /// Finds an existing action that already uses [candidate], excluding [exceptAction].
  EditorShortcutAction? findConflict(
    EditorShortcutAction exceptAction,
    EditorShortcutBinding candidate,
  ) {
    for (final action in EditorShortcutAction.values) {
      if (action == exceptAction) continue;
      if (bindingFor(action).sameCombo(candidate)) {
        return action;
      }
    }
    return null;
  }

  String encodeJson() {
    final map = <String, dynamic>{
      for (final action in EditorShortcutAction.values)
        action.storageKey: bindingFor(action).toJson(),
    };
    return jsonEncode(map);
  }

  static EditorShortcutsConfig decodeJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) return defaults;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return defaults;
      final merged = Map<EditorShortcutAction, EditorShortcutBinding>.from(defaultBindings);
      for (final action in EditorShortcutAction.values) {
        final entry = decoded[action.storageKey];
        if (entry is Map) {
          try {
            merged[action] =
                EditorShortcutBinding.fromJson(Map<String, dynamic>.from(entry));
          } catch (_) {}
        }
      }
      return EditorShortcutsConfig(bindings: Map.unmodifiable(merged));
    } catch (_) {
      return defaults;
    }
  }
}
