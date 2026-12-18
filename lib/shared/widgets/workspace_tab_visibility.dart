import 'package:flutter/widgets.dart';

/// Tracks whether an ancestor tab inside an [IndexedStack] (such as
/// `WorkspaceShell`) is currently selected and visible.
///
/// Needed because [IndexedStack] keeps inactive children mounted without
/// inserting [Offstage] widgets, so platform plugins like `desktop_drop`
/// and global `HardwareKeyboard` listeners would otherwise continue firing
/// on hidden tabs (e.g. uploading to the first tab's auto-selected project).
class WorkspaceTabVisibility extends InheritedWidget {
  const WorkspaceTabVisibility({
    super.key,
    required this.isVisible,
    required super.child,
  });

  final bool isVisible;

  /// Registers a dependency so [DropTarget.enable] updates immediately when
  /// the user switches tabs.
  static bool isTabVisibleOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<WorkspaceTabVisibility>();
    return scope?.isVisible ?? true;
  }

  /// Non-subscribing read suitable for event callbacks such as
  /// `HardwareKeyboard` handlers and drag-and-drop callbacks.
  static bool readIsTabVisible(BuildContext context) {
    final element = context.getElementForInheritedWidgetOfExactType<WorkspaceTabVisibility>();
    final scope = element?.widget as WorkspaceTabVisibility?;
    return scope?.isVisible ?? true;
  }

  @override
  bool updateShouldNotify(WorkspaceTabVisibility oldWidget) =>
      isVisible != oldWidget.isVisible;
}
