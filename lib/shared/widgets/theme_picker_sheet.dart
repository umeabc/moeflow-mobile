import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:moeflow_mobile/core/theme/moeflow_palette.dart';

bool _isZh(String localeCode) =>
    localeCode.trim().toLowerCase().startsWith('zh');

/// Interactive modal bottom sheet allowing users to pick among the 4
/// MoeFlow palettes, Light / Dark / System brightness, and Simplified Chinese /
/// English language.
class ThemePickerSheet extends StatelessWidget {
  const ThemePickerSheet({
    super.key,
    required this.currentPalette,
    required this.currentThemeMode,
    required this.currentLocaleCode,
    required this.onPaletteChanged,
    required this.onThemeModeChanged,
    required this.onLocaleChanged,
  });

  final MoeflowPaletteId currentPalette;
  final ThemeMode currentThemeMode;
  final String currentLocaleCode;
  final ValueChanged<MoeflowPaletteId> onPaletteChanged;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final ValueChanged<String> onLocaleChanged;

  /// Opens [ThemePickerSheet] in a Material 3 modal bottom sheet that keeps
  /// visual selection synchronized immediately as options are tapped.
  static Future<void> show(
    BuildContext context, {
    required MoeflowPaletteId currentPalette,
    required ThemeMode currentThemeMode,
    required String currentLocaleCode,
    required ValueChanged<MoeflowPaletteId> onPaletteChanged,
    required ValueChanged<ThemeMode> onThemeModeChanged,
    required ValueChanged<String> onLocaleChanged,
  }) {
    var selectedPalette = currentPalette;
    var selectedThemeMode = currentThemeMode;
    var selectedLocale = currentLocaleCode;

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return ThemePickerSheet(
              currentPalette: selectedPalette,
              currentThemeMode: selectedThemeMode,
              currentLocaleCode: selectedLocale,
              onPaletteChanged: (next) {
                setModalState(() => selectedPalette = next);
                onPaletteChanged(next);
              },
              onThemeModeChanged: (next) {
                setModalState(() => selectedThemeMode = next);
                onThemeModeChanged(next);
              },
              onLocaleChanged: (next) {
                setModalState(() => selectedLocale = next);
                onLocaleChanged(next);
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = _isZh(currentLocaleCode);
    final normalizedLocale = isZh ? 'zh-CN' : 'en';
    final Brightness previewBrightness = switch (currentThemeMode) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.light => Brightness.light,
      ThemeMode.system => MediaQuery.platformBrightnessOf(context),
    };

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _GradientSwatchDot(
                  colors: currentPalette.swatchPreviewColors,
                  size: 16,
                  borderColor: tokens.borderStrong,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isZh ? '外观与语言' : 'Appearance & Language',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  tooltip: isZh ? '关闭' : 'Close',
                  icon: Icon(
                    Icons.close_rounded,
                    color: tokens.textSecondary,
                  ),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _SectionLabel(
              text: isZh ? '主题配色' : 'Theme Palette',
              tokens: tokens,
            ),
            const SizedBox(height: 10),
            _PaletteGrid(
              selectedPalette: currentPalette,
              previewBrightness: previewBrightness,
              localeCode: currentLocaleCode,
              onPaletteSelected: onPaletteChanged,
            ),
            const SizedBox(height: 20),
            _SectionLabel(
              text: isZh ? '明暗模式' : 'Brightness',
              tokens: tokens,
            ),
            const SizedBox(height: 10),
            SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.light,
                  icon: const Icon(Icons.light_mode_outlined, size: 18),
                  label: Text(isZh ? '浅色' : 'Light'),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.dark,
                  icon: const Icon(Icons.dark_mode_outlined, size: 18),
                  label: Text(isZh ? '深色' : 'Dark'),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.system,
                  icon: const Icon(Icons.brightness_auto_outlined, size: 18),
                  label: Text(isZh ? '系统' : 'System'),
                ),
              ],
              selected: {currentThemeMode},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  onThemeModeChanged(selection.first);
                }
              },
            ),
            const SizedBox(height: 20),
            _SectionLabel(
              text: isZh ? '界面语言' : 'Language',
              tokens: tokens,
            ),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment<String>(
                  value: 'zh-CN',
                  icon: Icon(Icons.translate_rounded, size: 18),
                  label: Text('简体中文'),
                ),
                ButtonSegment<String>(
                  value: 'en',
                  icon: Icon(Icons.language_rounded, size: 18),
                  label: Text('English'),
                ),
              ],
              selected: {normalizedLocale},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  onLocaleChanged(selection.first);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.text,
    required this.tokens,
  });

  final String text;
  final MoeflowThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: tokens.textSecondary,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
    );
  }
}

class _PaletteGrid extends StatelessWidget {
  const _PaletteGrid({
    required this.selectedPalette,
    required this.previewBrightness,
    required this.localeCode,
    required this.onPaletteSelected,
  });

  final MoeflowPaletteId selectedPalette;
  final Brightness previewBrightness;
  final String localeCode;
  final ValueChanged<MoeflowPaletteId> onPaletteSelected;

  @override
  Widget build(BuildContext context) {
    const palettes = MoeflowPaletteId.values;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _PaletteOptionCard(
                paletteId: palettes[0],
                isSelected: selectedPalette == palettes[0],
                previewBrightness: previewBrightness,
                localeCode: localeCode,
                onTap: () => onPaletteSelected(palettes[0]),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PaletteOptionCard(
                paletteId: palettes[1],
                isSelected: selectedPalette == palettes[1],
                previewBrightness: previewBrightness,
                localeCode: localeCode,
                onTap: () => onPaletteSelected(palettes[1]),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _PaletteOptionCard(
                paletteId: palettes[2],
                isSelected: selectedPalette == palettes[2],
                previewBrightness: previewBrightness,
                localeCode: localeCode,
                onTap: () => onPaletteSelected(palettes[2]),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PaletteOptionCard(
                paletteId: palettes[3],
                isSelected: selectedPalette == palettes[3],
                previewBrightness: previewBrightness,
                localeCode: localeCode,
                onTap: () => onPaletteSelected(palettes[3]),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PaletteOptionCard extends StatelessWidget {
  const _PaletteOptionCard({
    required this.paletteId,
    required this.isSelected,
    required this.previewBrightness,
    required this.localeCode,
    required this.onTap,
  });

  final MoeflowPaletteId paletteId;
  final bool isSelected;
  final Brightness previewBrightness;
  final String localeCode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hostTokens = MoeflowThemeTokens.of(context);
    final previewTokens = MoeflowThemeTokens.resolve(
      paletteId,
      previewBrightness,
    );
    final Color activeBorder = previewTokens.isDark
        ? previewTokens.primaryAccent
        : previewTokens.deepAccent;
    final radius = BorderRadius.circular(14);

    return Semantics(
      button: true,
      selected: isSelected,
      label: paletteId.label(localeCode),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 104),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isSelected
                ? previewTokens.componentSelected
                : previewTokens.surface,
            borderRadius: radius,
            border: Border.all(
              color: isSelected ? activeBorder : hostTokens.border,
              width: isSelected ? 2 : 1,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: previewTokens.primaryAccent.withValues(
                        alpha: 0.16,
                      ),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(isSelected ? 12 : 13),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                splashColor: previewTokens.primaryAccent.withValues(
                  alpha: 0.14,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 4,
                      decoration: BoxDecoration(
                        gradient: previewTokens.ribbonGradient,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              for (int i = 0;
                                  i < paletteId.swatchPreviewColors.length;
                                  i++) ...[
                                if (i > 0) const SizedBox(width: 5),
                                Container(
                                  width: 11,
                                  height: 11,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: paletteId.swatchPreviewColors[i],
                                    border: Border.all(
                                      color: Colors.black.withValues(
                                        alpha: 0.12,
                                      ),
                                      width: 0.8,
                                    ),
                                  ),
                                ),
                              ],
                              const Spacer(),
                              if (isSelected)
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 17,
                                  color: activeBorder,
                                )
                              else
                                Icon(
                                  Icons.circle_outlined,
                                  size: 17,
                                  color: previewTokens.borderStrong,
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            paletteId.label(localeCode),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: previewTokens.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            paletteId.subtitle(localeCode),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: previewTokens.textSecondary,
                              fontSize: 11.5,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sleek frosted pill bar (matching `LoginQuickSettings.tsx`) offering a
/// live palette swatch dot, quick dark-mode toggle, quick language toggle,
/// and tap-to-open [ThemePickerSheet].
class LoginQuickSettingsPill extends StatelessWidget {
  const LoginQuickSettingsPill({
    super.key,
    required this.currentPalette,
    required this.currentThemeMode,
    required this.currentLocaleCode,
    required this.onPaletteChanged,
    required this.onThemeModeChanged,
    required this.onLocaleChanged,
  });

  final MoeflowPaletteId currentPalette;
  final ThemeMode currentThemeMode;
  final String currentLocaleCode;
  final ValueChanged<MoeflowPaletteId> onPaletteChanged;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final ValueChanged<String> onLocaleChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = _isZh(currentLocaleCode);
    final isCurrentlyDark = currentThemeMode == ThemeMode.dark ||
        (currentThemeMode == ThemeMode.system &&
            Theme.of(context).brightness == Brightness.dark);

    final pillRadius = BorderRadius.circular(24);

    return ClipRRect(
      borderRadius: pillRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          decoration: BoxDecoration(
            color: tokens.surface.withValues(
              alpha: tokens.isDark ? 0.84 : 0.88,
            ),
            borderRadius: pillRadius,
            border: Border.all(color: tokens.border, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: tokens.isDark ? 0.28 : 0.06,
                ),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PillSegmentButton(
                  tooltip: isZh ? '选择主题配色' : 'Choose theme palette',
                  onTap: () => ThemePickerSheet.show(
                    context,
                    currentPalette: currentPalette,
                    currentThemeMode: currentThemeMode,
                    currentLocaleCode: currentLocaleCode,
                    onPaletteChanged: onPaletteChanged,
                    onThemeModeChanged: onThemeModeChanged,
                    onLocaleChanged: onLocaleChanged,
                  ),
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _GradientSwatchDot(
                        colors: currentPalette.swatchPreviewColors,
                        size: 12,
                        borderColor: Colors.black.withValues(alpha: 0.16),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        isZh ? '主题' : 'Theme',
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                _PillDivider(color: tokens.border),
                _PillSegmentButton(
                  tooltip: isZh ? '切换明暗模式' : 'Toggle dark mode',
                  onTap: () => onThemeModeChanged(
                    isCurrentlyDark ? ThemeMode.light : ThemeMode.dark,
                  ),
                  child: Icon(
                    isCurrentlyDark
                        ? Icons.dark_mode_rounded
                        : Icons.light_mode_rounded,
                    size: 18,
                    color: tokens.textPrimary,
                  ),
                ),
                _PillDivider(color: tokens.border),
                _PillSegmentButton(
                  tooltip: isZh ? '切换语言' : 'Switch language',
                  onTap: () => onLocaleChanged(isZh ? 'en' : 'zh-CN'),
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(24),
                  ),
                  child: Text(
                    isZh ? '中文' : 'EN',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PillDivider extends StatelessWidget {
  const _PillDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 20,
      child: VerticalDivider(width: 1, thickness: 1, color: color),
    );
  }
}

class _PillSegmentButton extends StatelessWidget {
  const _PillSegmentButton({
    required this.tooltip,
    required this.onTap,
    required this.child,
    this.borderRadius,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class _GradientSwatchDot extends StatelessWidget {
  const _GradientSwatchDot({
    required this.colors,
    required this.size,
    required this.borderColor,
  });

  final List<Color> colors;
  final double size;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: borderColor, width: 1),
      ),
    );
  }
}
