import 'package:material_ui/material_ui.dart';
import 'package:moeflow_mobile/core/theme/moeflow_palette.dart';

/// Builds a complete Material 3 [ThemeData] backed by [MoeflowThemeTokens]
/// for any `(palette, brightness)` combination.
ThemeData buildMoeflowTheme({
  required MoeflowPaletteId palette,
  required Brightness brightness,
}) {
  final tokens = MoeflowThemeTokens.resolve(palette, brightness);
  final isDark = brightness == Brightness.dark;

  // Classic Pink keeps #FF657C as its signature brand accent, while light
  // interactive text/fill roles step to deepAccent (#C93452) for >= 4.5:1 AA.
  final Color m3Primary = !isDark && palette == MoeflowPaletteId.classicPink
      ? tokens.deepAccent
      : tokens.primaryAccent;
  final Color m3OnPrimary = isDark ? _darkOnPrimary(palette) : Colors.white;
  final Color activeForeground = isDark ? tokens.primaryAccent : m3Primary;

  final colorScheme = ColorScheme(
    brightness: brightness,
    primary: m3Primary,
    onPrimary: m3OnPrimary,
    primaryContainer: tokens.componentSelected,
    onPrimaryContainer: isDark ? tokens.textPrimary : tokens.deepAccent,
    secondary: tokens.deepAccent,
    onSecondary: isDark ? const Color(0xFF0A121C) : Colors.white,
    secondaryContainer: tokens.elevated,
    onSecondaryContainer: tokens.textPrimary,
    tertiary: tokens.focusRing,
    onTertiary: isDark ? const Color(0xFF06151C) : Colors.white,
    tertiaryContainer: tokens.componentMuted,
    onTertiaryContainer: tokens.textSecondary,
    error: tokens.errorColor,
    onError: isDark ? const Color(0xFF280507) : Colors.white,
    surface: tokens.surface,
    onSurface: tokens.textPrimary,
    surfaceContainerLowest: tokens.surface,
    surfaceContainerLow: tokens.canvas,
    surfaceContainer: tokens.elevated,
    surfaceContainerHigh: tokens.componentMuted,
    surfaceContainerHighest: tokens.componentHover,
    onSurfaceVariant: tokens.textSecondary,
    outline: tokens.borderStrong,
    outlineVariant: tokens.border,
    shadow: Colors.black.withValues(alpha: isDark ? 0.45 : 0.10),
    scrim: Colors.black.withValues(alpha: isDark ? 0.65 : 0.38),
    inverseSurface:
        isDark ? const Color(0xFFF4F6FA) : const Color(0xFF1D2432),
    onInverseSurface: isDark ? const Color(0xFF1A1E26) : Colors.white,
    inversePrimary: tokens.primaryAccent,
  );

  final borderRadius12 = BorderRadius.circular(12);
  OutlineInputBorder outlineBorder(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: borderRadius12,
      borderSide: BorderSide(color: color, width: width),
    );
  }

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: tokens.canvas,
    canvasColor: tokens.canvas,
    cardColor: tokens.surface,
    dividerColor: tokens.border,
    splashColor: tokens.primaryAccent.withValues(alpha: 0.10),
    highlightColor: tokens.componentHover.withValues(alpha: 0.55),
    focusColor: tokens.focusRing.withValues(alpha: 0.16),
    hoverColor: tokens.componentHover,
    extensions: <ThemeExtension<dynamic>>[tokens],
    textTheme: TextTheme(
      headlineSmall: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      titleLarge: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
      titleMedium: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w600,
      ),
      titleSmall: TextStyle(
        color: tokens.textSecondary,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: TextStyle(color: tokens.textPrimary),
      bodyMedium: TextStyle(color: tokens.textPrimary),
      bodySmall: TextStyle(color: tokens.textSecondary),
      labelLarge: TextStyle(
        color: tokens.textPrimary,
        fontWeight: FontWeight.w600,
      ),
      labelMedium: TextStyle(color: tokens.textSecondary),
      labelSmall: TextStyle(color: tokens.textMuted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: tokens.surface,
      foregroundColor: tokens.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      iconTheme: IconThemeData(color: tokens.textPrimary),
      actionsIconTheme: IconThemeData(color: tokens.textSecondary),
      titleTextStyle: TextStyle(
        color: tokens.textPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      shape: Border(
        bottom: BorderSide(color: tokens.border, width: 1),
      ),
    ),
    cardTheme: CardThemeData(
      color: tokens.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: tokens.border, width: 1),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.overlaySurface,
      surfaceTintColor: Colors.transparent,
      elevation: isDark ? 8 : 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: tokens.border, width: 1),
      ),
      titleTextStyle: TextStyle(
        color: tokens.textPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: TextStyle(
        color: tokens.textSecondary,
        fontSize: 14,
        height: 1.5,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: tokens.overlaySurface,
      modalBackgroundColor: tokens.overlaySurface,
      surfaceTintColor: Colors.transparent,
      elevation: isDark ? 8 : 4,
      showDragHandle: true,
      dragHandleColor: tokens.borderStrong,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: tokens.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: tokens.componentSelected,
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? activeForeground : tokens.textMuted,
          size: 24,
        );
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          color: selected ? activeForeground : tokens.textMuted,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        );
      }),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: activeForeground,
      unselectedLabelColor: tokens.textMuted,
      indicatorColor: activeForeground,
      dividerColor: tokens.border,
      labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      unselectedLabelStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: tokens.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: TextStyle(color: tokens.textMuted, fontSize: 14),
      labelStyle: TextStyle(color: tokens.textSecondary, fontSize: 14),
      floatingLabelStyle: TextStyle(
        color: tokens.focusRing,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      prefixIconColor: tokens.textMuted,
      suffixIconColor: tokens.textMuted,
      border: outlineBorder(tokens.border),
      enabledBorder: outlineBorder(tokens.border),
      focusedBorder: outlineBorder(tokens.focusRing, width: 2),
      errorBorder: outlineBorder(tokens.errorColor, width: 1.2),
      focusedErrorBorder: outlineBorder(tokens.errorColor, width: 2),
      disabledBorder: outlineBorder(tokens.border.withValues(alpha: 0.55)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: tokens.elevated,
      selectedColor: tokens.componentSelected,
      disabledColor: tokens.componentMuted,
      secondarySelectedColor: tokens.componentSelected,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      labelStyle: TextStyle(
        color: tokens.textPrimary,
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
      ),
      secondaryLabelStyle: TextStyle(
        color: activeForeground,
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
      ),
      checkmarkColor: activeForeground,
      side: BorderSide(color: tokens.border, width: 1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: isDark ? tokens.elevated : const Color(0xFF1D2432),
      contentTextStyle: TextStyle(
        color: isDark ? tokens.textPrimary : Colors.white,
        fontSize: 14,
        height: 1.4,
      ),
      actionTextColor: isDark ? tokens.primaryAccent : const Color(0xFF7DD3FC),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isDark ? tokens.borderStrong : Colors.transparent,
          width: 1,
        ),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: tokens.border,
      thickness: 1,
      space: 1,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: tokens.ctaGradient.colors.first,
      foregroundColor: Colors.white,
      elevation: 3,
      highlightElevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(48, 44)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return isDark ? tokens.componentSelected : tokens.surface;
          }
          return tokens.elevated;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return tokens.textMuted;
          }
          if (states.contains(WidgetState.selected)) {
            return activeForeground;
          }
          return tokens.textSecondary;
        }),
        side: WidgetStatePropertyAll(
          BorderSide(color: tokens.border, width: 1),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        textStyle: WidgetStateProperty.resolveWith((states) {
          return TextStyle(
            fontSize: 13.5,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
          );
        }),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: tokens.overlaySurface,
      surfaceTintColor: Colors.transparent,
      elevation: isDark ? 8 : 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: tokens.border, width: 1),
      ),
      textStyle: TextStyle(color: tokens.textPrimary, fontSize: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: tokens.ctaGradient.colors.first,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: tokens.textPrimary,
        minimumSize: const Size(48, 48),
        side: BorderSide(color: tokens.borderStrong, width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: activeForeground,
        minimumSize: const Size(48, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return m3OnPrimary;
        }
        return tokens.textMuted;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return m3Primary;
        }
        return tokens.componentMuted;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return Colors.transparent;
        }
        return tokens.borderStrong;
      }),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return m3Primary;
        }
        return Colors.transparent;
      }),
      checkColor: WidgetStatePropertyAll(m3OnPrimary),
      side: BorderSide(color: tokens.borderStrong, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: tokens.textSecondary,
      textColor: tokens.textPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

Color _darkOnPrimary(MoeflowPaletteId palette) {
  switch (palette) {
    case MoeflowPaletteId.classicPink:
      return const Color(0xFF1F080D);
    case MoeflowPaletteId.azure:
      return const Color(0xFF071629);
    case MoeflowPaletteId.sparkleShower:
      return const Color(0xFF061A18);
    case MoeflowPaletteId.zinrai:
      return const Color(0xFF14061F);
  }
}
