import 'package:material_ui/material_ui.dart';

bool _isChineseLocale(String localeCode) =>
    localeCode.trim().toLowerCase().startsWith('zh');

/// Supported MoeFlow irohamod color palettes, each orthogonal to Light / Dark
/// brightness (`8` resolved theme combinations total).
enum MoeflowPaletteId {
  classicPink,
  azure,
  sparkleShower,
  zinrai;

  /// Canonical storage key matching the web frontend (`iroha16-fix17`).
  String get storageKey {
    switch (this) {
      case MoeflowPaletteId.classicPink:
        return 'default';
      case MoeflowPaletteId.azure:
        return 'azure';
      case MoeflowPaletteId.sparkleShower:
        return 'sparkle-shower';
      case MoeflowPaletteId.zinrai:
        return 'zinrai';
    }
  }

  /// Normalizes persisted palette keys; unknown values and removed legacy
  /// palettes (`miku`, `resort-anthem`) fall back to [classicPink].
  static MoeflowPaletteId fromStorageKey(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'azure':
        return MoeflowPaletteId.azure;
      case 'sparkle-shower':
        return MoeflowPaletteId.sparkleShower;
      case 'zinrai':
        return MoeflowPaletteId.zinrai;
      case 'default':
      case 'miku':
      case 'resort-anthem':
      default:
        return MoeflowPaletteId.classicPink;
    }
  }

  /// Localized display label for the palette.
  String label(String localeCode) {
    final isZh = _isChineseLocale(localeCode);
    switch (this) {
      case MoeflowPaletteId.classicPink:
        return isZh ? '默认粉色' : 'Classic Pink';
      case MoeflowPaletteId.azure:
        return isZh ? '蔚蓝档案' : 'Blue Archive';
      case MoeflowPaletteId.sparkleShower:
        return 'Sparkle Shower';
      case MoeflowPaletteId.zinrai:
        return 'ZINRAI';
    }
  }

  /// Brief evocative bilingual description of the palette's visual identity.
  String subtitle(String localeCode) {
    final isZh = _isChineseLocale(localeCode);
    switch (this) {
      case MoeflowPaletteId.classicPink:
        return isZh ? '经典樱粉白纸与暖金点缀' : 'Signature sakura pink with warm gold';
      case MoeflowPaletteId.azure:
        return isZh ? '基沃托斯晴空白与静谧夜蓝' : 'Airy Kivotos sky & Sanctum night';
      case MoeflowPaletteId.sparkleShower:
        return isZh ? '汽水薄荷白霜与青柠苏打气泡' : 'Frosted soda mint, aqua & sparkle lime';
      case MoeflowPaletteId.zinrai:
        return isZh ? '和纸藤紫、夜靛与数码雅霓虹' : 'Washi wisteria, indigo & Digital Miyabi';
    }
  }

  /// Two to three signature colors rendered inside live swatch dots and chips.
  List<Color> get swatchPreviewColors {
    switch (this) {
      case MoeflowPaletteId.classicPink:
        return const [Color(0xFFFF657C), Color(0xFFFFB3BC), Color(0xFFF2B64B)];
      case MoeflowPaletteId.azure:
        return const [Color(0xFF1273DE), Color(0xFF38BDF8), Color(0xFF85D7FF)];
      case MoeflowPaletteId.sparkleShower:
        return const [Color(0xFF00AB95), Color(0xFF5AE7D9), Color(0xFFBFFE40)];
      case MoeflowPaletteId.zinrai:
        return const [Color(0xFF9B00E3), Color(0xFFF677E2), Color(0xFF00DAE2)];
    }
  }
}

/// Four-mode collaboration workflow derived from `withProofread` and `withAuthor`.
enum ProjectWorkflowMode {
  translateTypeset,
  translateProofreadTypeset,
  translateTypesetAuthor,
  fullWorkflow;

  /// Resolves the workflow mode from project flags.
  static ProjectWorkflowMode fromFlags({
    required bool withProofread,
    required bool withAuthor,
  }) {
    if (!withProofread) {
      return withAuthor
          ? ProjectWorkflowMode.translateTypesetAuthor
          : ProjectWorkflowMode.translateTypeset;
    }
    return withAuthor
        ? ProjectWorkflowMode.fullWorkflow
        : ProjectWorkflowMode.translateProofreadTypeset;
  }

  /// Compact badge label for list cards and dense chips.
  String shortLabel(String localeCode) {
    final isZh = _isChineseLocale(localeCode);
    switch (this) {
      case ProjectWorkflowMode.translateTypeset:
        return isZh ? '翻嵌' : 'TL+TS';
      case ProjectWorkflowMode.translateProofreadTypeset:
        return isZh ? '翻校嵌' : 'TL+PR+TS';
      case ProjectWorkflowMode.translateTypesetAuthor:
        return isZh ? '翻嵌作' : 'TL+TS+AU';
      case ProjectWorkflowMode.fullWorkflow:
        return isZh ? '翻校嵌作' : 'TL+PR+TS+AU';
    }
  }

  /// Descriptive workflow sequence label.
  String fullLabel(String localeCode) {
    final isZh = _isChineseLocale(localeCode);
    switch (this) {
      case ProjectWorkflowMode.translateTypeset:
        return isZh ? '翻译 → 嵌字' : 'Translate → Typeset';
      case ProjectWorkflowMode.translateProofreadTypeset:
        return isZh ? '翻译 → 校对 → 嵌字' : 'Translate → Proofread → Typeset';
      case ProjectWorkflowMode.translateTypesetAuthor:
        return isZh ? '翻译 → 嵌字 · 含原作者' : 'Translate → Typeset · Author';
      case ProjectWorkflowMode.fullWorkflow:
        return isZh
            ? '翻译 → 校对 → 嵌字 · 含原作者'
            : 'Translate → Proofread → Typeset · Author';
    }
  }
}

/// Complete design token set for MoeFlow irohamod palettes and semantic chrome.
@immutable
class MoeflowThemeTokens extends ThemeExtension<MoeflowThemeTokens> {
  const MoeflowThemeTokens({
    required this.palette,
    required this.brightness,
    required this.canvas,
    required this.surface,
    required this.elevated,
    required this.overlaySurface,
    required this.componentMuted,
    required this.componentHover,
    required this.componentSelected,
    required this.border,
    required this.borderStrong,
    required this.focusRing,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.primaryAccent,
    required this.deepAccent,
    required this.ctaGradient,
    required this.ribbonGradient,
    required this.haloGlow,
    required this.haloRing,
    required this.successColor,
    required this.warningColor,
    required this.errorColor,
    required this.typesetDoneSurface,
    required this.typesetDoneBorder,
    required this.insideMarkerColor,
    required this.outsideMarkerColor,
    required this.authorMarkerColor,
  });

  final MoeflowPaletteId palette;
  final Brightness brightness;
  final Color canvas;
  final Color surface;
  final Color elevated;
  final Color overlaySurface;
  final Color componentMuted;
  final Color componentHover;
  final Color componentSelected;
  final Color border;
  final Color borderStrong;
  final Color focusRing;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color primaryAccent;
  final Color deepAccent;
  final LinearGradient ctaGradient;
  final LinearGradient ribbonGradient;
  final Color haloGlow;
  final Color haloRing;
  final Color successColor;
  final Color warningColor;
  final Color errorColor;
  final Color typesetDoneSurface;
  final Color typesetDoneBorder;
  final Color insideMarkerColor;
  final Color outsideMarkerColor;
  final Color authorMarkerColor;

  bool get isDark => brightness == Brightness.dark;

  /// Resolves exact tokens for any `(palette, brightness)` combination.
  static MoeflowThemeTokens resolve(
    MoeflowPaletteId palette,
    Brightness brightness,
  ) {
    final isDark = brightness == Brightness.dark;
    switch (palette) {
      case MoeflowPaletteId.classicPink:
        return isDark ? _classicPinkDark : _classicPinkLight;
      case MoeflowPaletteId.azure:
        return isDark ? _azureDark : _azureLight;
      case MoeflowPaletteId.sparkleShower:
        return isDark ? _sparkleShowerDark : _sparkleShowerLight;
      case MoeflowPaletteId.zinrai:
        return isDark ? _zinraiDark : _zinraiLight;
    }
  }

  /// Reads [MoeflowThemeTokens] from the ambient [ThemeData], falling back to
  /// [MoeflowPaletteId.classicPink] matching the ambient brightness if absent.
  static MoeflowThemeTokens of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<MoeflowThemeTokens>() ??
        resolve(MoeflowPaletteId.classicPink, theme.brightness);
  }

  /// Background fill for a project workflow mode badge.
  Color modeBadgeBackground(ProjectWorkflowMode mode) {
    switch (mode) {
      case ProjectWorkflowMode.translateTypeset:
        return isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
      case ProjectWorkflowMode.translateProofreadTypeset:
        return isDark ? const Color(0xFF112545) : const Color(0xFFE6F4FF);
      case ProjectWorkflowMode.translateTypesetAuthor:
        return isDark ? const Color(0xFF24153B) : const Color(0xFFF9F0FF);
      case ProjectWorkflowMode.fullWorkflow:
        return isDark ? const Color(0xFF361327) : const Color(0xFFFFF0F6);
    }
  }

  /// Foreground text/icon color for a project workflow mode badge (>= 4.9:1).
  Color modeBadgeForeground(ProjectWorkflowMode mode) {
    switch (mode) {
      case ProjectWorkflowMode.translateTypeset:
        return isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
      case ProjectWorkflowMode.translateProofreadTypeset:
        return isDark ? const Color(0xFF69B1FF) : const Color(0xFF0958D9);
      case ProjectWorkflowMode.translateTypesetAuthor:
        return isDark ? const Color(0xFFD3ADF7) : const Color(0xFF642AB5);
      case ProjectWorkflowMode.fullWorkflow:
        return isDark ? const Color(0xFFFF85C0) : const Color(0xFFC41D7F);
    }
  }

  /// Border stroke color for a project workflow mode badge.
  Color modeBadgeBorder(ProjectWorkflowMode mode) {
    switch (mode) {
      case ProjectWorkflowMode.translateTypeset:
        return isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
      case ProjectWorkflowMode.translateProofreadTypeset:
        return isDark ? const Color(0xFF1D4680) : const Color(0xFF91CAFF);
      case ProjectWorkflowMode.translateTypesetAuthor:
        return isDark ? const Color(0xFF512F82) : const Color(0xFFD3ADF7);
      case ProjectWorkflowMode.fullWorkflow:
        return isDark ? const Color(0xFF7A2454) : const Color(0xFFFFADD2);
    }
  }

  @override
  MoeflowThemeTokens copyWith({
    MoeflowPaletteId? palette,
    Brightness? brightness,
    Color? canvas,
    Color? surface,
    Color? elevated,
    Color? overlaySurface,
    Color? componentMuted,
    Color? componentHover,
    Color? componentSelected,
    Color? border,
    Color? borderStrong,
    Color? focusRing,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? primaryAccent,
    Color? deepAccent,
    LinearGradient? ctaGradient,
    LinearGradient? ribbonGradient,
    Color? haloGlow,
    Color? haloRing,
    Color? successColor,
    Color? warningColor,
    Color? errorColor,
    Color? typesetDoneSurface,
    Color? typesetDoneBorder,
    Color? insideMarkerColor,
    Color? outsideMarkerColor,
    Color? authorMarkerColor,
  }) {
    return MoeflowThemeTokens(
      palette: palette ?? this.palette,
      brightness: brightness ?? this.brightness,
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      elevated: elevated ?? this.elevated,
      overlaySurface: overlaySurface ?? this.overlaySurface,
      componentMuted: componentMuted ?? this.componentMuted,
      componentHover: componentHover ?? this.componentHover,
      componentSelected: componentSelected ?? this.componentSelected,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      focusRing: focusRing ?? this.focusRing,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      primaryAccent: primaryAccent ?? this.primaryAccent,
      deepAccent: deepAccent ?? this.deepAccent,
      ctaGradient: ctaGradient ?? this.ctaGradient,
      ribbonGradient: ribbonGradient ?? this.ribbonGradient,
      haloGlow: haloGlow ?? this.haloGlow,
      haloRing: haloRing ?? this.haloRing,
      successColor: successColor ?? this.successColor,
      warningColor: warningColor ?? this.warningColor,
      errorColor: errorColor ?? this.errorColor,
      typesetDoneSurface: typesetDoneSurface ?? this.typesetDoneSurface,
      typesetDoneBorder: typesetDoneBorder ?? this.typesetDoneBorder,
      insideMarkerColor: insideMarkerColor ?? this.insideMarkerColor,
      outsideMarkerColor: outsideMarkerColor ?? this.outsideMarkerColor,
      authorMarkerColor: authorMarkerColor ?? this.authorMarkerColor,
    );
  }

  @override
  MoeflowThemeTokens lerp(covariant MoeflowThemeTokens? other, double t) {
    if (other == null) {
      return this;
    }
    return MoeflowThemeTokens(
      palette: t < 0.5 ? palette : other.palette,
      brightness: t < 0.5 ? brightness : other.brightness,
      canvas: Color.lerp(canvas, other.canvas, t) ?? canvas,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      elevated: Color.lerp(elevated, other.elevated, t) ?? elevated,
      overlaySurface:
          Color.lerp(overlaySurface, other.overlaySurface, t) ?? overlaySurface,
      componentMuted:
          Color.lerp(componentMuted, other.componentMuted, t) ?? componentMuted,
      componentHover:
          Color.lerp(componentHover, other.componentHover, t) ?? componentHover,
      componentSelected:
          Color.lerp(componentSelected, other.componentSelected, t) ??
              componentSelected,
      border: Color.lerp(border, other.border, t) ?? border,
      borderStrong:
          Color.lerp(borderStrong, other.borderStrong, t) ?? borderStrong,
      focusRing: Color.lerp(focusRing, other.focusRing, t) ?? focusRing,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      primaryAccent:
          Color.lerp(primaryAccent, other.primaryAccent, t) ?? primaryAccent,
      deepAccent: Color.lerp(deepAccent, other.deepAccent, t) ?? deepAccent,
      ctaGradient: t < 0.5 ? ctaGradient : other.ctaGradient,
      ribbonGradient: t < 0.5 ? ribbonGradient : other.ribbonGradient,
      haloGlow: Color.lerp(haloGlow, other.haloGlow, t) ?? haloGlow,
      haloRing: Color.lerp(haloRing, other.haloRing, t) ?? haloRing,
      successColor:
          Color.lerp(successColor, other.successColor, t) ?? successColor,
      warningColor:
          Color.lerp(warningColor, other.warningColor, t) ?? warningColor,
      errorColor: Color.lerp(errorColor, other.errorColor, t) ?? errorColor,
      typesetDoneSurface:
          Color.lerp(typesetDoneSurface, other.typesetDoneSurface, t) ??
              typesetDoneSurface,
      typesetDoneBorder:
          Color.lerp(typesetDoneBorder, other.typesetDoneBorder, t) ??
              typesetDoneBorder,
      insideMarkerColor:
          Color.lerp(insideMarkerColor, other.insideMarkerColor, t) ??
              insideMarkerColor,
      outsideMarkerColor:
          Color.lerp(outsideMarkerColor, other.outsideMarkerColor, t) ??
              outsideMarkerColor,
      authorMarkerColor:
          Color.lerp(authorMarkerColor, other.authorMarkerColor, t) ??
              authorMarkerColor,
    );
  }

  // Shared semantic status colors (kept consistent across palettes per fix17).
  static const Color _lightSuccess = Color(0xFF52C41A);
  static const Color _darkSuccess = Color(0xFF52C41A);
  static const Color _lightWarning = Color(0xFFFAAD14);
  static const Color _darkWarning = Color(0xFFFAAD14);
  static const Color _lightError = Color(0xFFF5222D);
  static const Color _darkError = Color(0xFFFF4D4F);
  static const Color _lightTypesetSurface = Color(0xFFF2FCEE);
  static const Color _darkTypesetSurface = Color(0xFF132818);
  static const Color _typesetBorder = Color(0xFF52C41A);

  // Shared marker colors (>= 4.5:1 contrast with white label numbers).
  static const Color _insideMarker = Color(0xFFD43353);
  static const Color _outsideMarker = Color(0xFF067C9E);
  static const Color _authorMarker = Color(0xFF7C3AED);

  static const LinearGradient _classicPinkRibbon = LinearGradient(
    colors: [
      Color(0xFFFF657C),
      Color(0xFFFF98A6),
      Color(0xFFF2B64B),
    ],
    stops: [0.0, 0.62, 1.0],
  );

  // Official 9-stop Digital Miyabi prismatic stream from guide34 / palettes.css.
  static const LinearGradient _zinraiPrismRibbon = LinearGradient(
    colors: [
      Color(0xFFC07DE5),
      Color(0xFF6FDBFD),
      Color(0xFFE0C6EA),
      Color(0xFFF677E2),
      Color(0xFF7DB9E8),
      Color(0xFFF677E2),
      Color(0xFFE0C6EA),
      Color(0xFF6FDBFD),
      Color(0xFFC07DE5),
    ],
    stops: [0.00, 0.12, 0.24, 0.36, 0.50, 0.63, 0.76, 0.89, 1.00],
  );

  static const MoeflowThemeTokens _classicPinkLight = MoeflowThemeTokens(
    palette: MoeflowPaletteId.classicPink,
    brightness: Brightness.light,
    canvas: Color(0xFFFDF4F6),
    surface: Color(0xFFFFFFFF),
    elevated: Color(0xFFFAFAFA),
    overlaySurface: Color(0xFFFFFFFF),
    componentMuted: Color(0xFFFAFAFA),
    componentHover: Color(0xFFEEEEEE),
    componentSelected: Color(0xFFFFF1F3),
    border: Color(0xFFDBDBDB),
    borderStrong: Color(0xFFBFBFBF),
    focusRing: Color(0xFFE0506A),
    textPrimary: Color(0xFF262626),
    textSecondary: Color(0xFF595959),
    textMuted: Color(0xFF737373),
    primaryAccent: Color(0xFFFF657C),
    deepAccent: Color(0xFFC93452),
    ctaGradient: LinearGradient(
      colors: [Color(0xFFC93452), Color(0xFFB32240)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    ribbonGradient: _classicPinkRibbon,
    haloGlow: Color(0x29FF657C),
    haloRing: Color(0x5CF2B64B),
    successColor: _lightSuccess,
    warningColor: _lightWarning,
    errorColor: _lightError,
    typesetDoneSurface: _lightTypesetSurface,
    typesetDoneBorder: _typesetBorder,
    insideMarkerColor: _insideMarker,
    outsideMarkerColor: _outsideMarker,
    authorMarkerColor: _authorMarker,
  );

  static const MoeflowThemeTokens _classicPinkDark = MoeflowThemeTokens(
    palette: MoeflowPaletteId.classicPink,
    brightness: Brightness.dark,
    canvas: Color(0xFF121212),
    surface: Color(0xFF1C1C1C),
    elevated: Color(0xFF262022),
    overlaySurface: Color(0xFF242424),
    componentMuted: Color(0xFF1F1F1F),
    componentHover: Color(0xFF2F2F2F),
    componentSelected: Color(0xFF2E171C),
    border: Color(0xFF3A3A3A),
    borderStrong: Color(0xFF595959),
    focusRing: Color(0xFFFF657C),
    textPrimary: Color(0xFFEAEAEA),
    textSecondary: Color(0xFFB8B2B4),
    textMuted: Color(0xFF948D8F),
    primaryAccent: Color(0xFFFF657C),
    deepAccent: Color(0xFFFF8F9C),
    ctaGradient: LinearGradient(
      colors: [Color(0xFFC93452), Color(0xFFB32240)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    ribbonGradient: _classicPinkRibbon,
    haloGlow: Color(0x1FFF657C),
    haloRing: Color(0x5CF2B64B),
    successColor: _darkSuccess,
    warningColor: _darkWarning,
    errorColor: _darkError,
    typesetDoneSurface: _darkTypesetSurface,
    typesetDoneBorder: _typesetBorder,
    insideMarkerColor: _insideMarker,
    outsideMarkerColor: _outsideMarker,
    authorMarkerColor: _authorMarker,
  );

  static const MoeflowThemeTokens _azureLight = MoeflowThemeTokens(
    palette: MoeflowPaletteId.azure,
    brightness: Brightness.light,
    canvas: Color(0xFFF4F8FD),
    surface: Color(0xFFFFFFFF),
    elevated: Color(0xFFEDF4FC),
    overlaySurface: Color(0xFFFFFFFF),
    componentMuted: Color(0xFFEDF4FC),
    componentHover: Color(0xFFE1EEFB),
    componentSelected: Color(0xFFE6F3FF),
    border: Color(0xFFCBDCF0),
    borderStrong: Color(0xFF94B8E0),
    focusRing: Color(0xFF0284C7),
    textPrimary: Color(0xFF142238),
    textSecondary: Color(0xFF3F5573),
    textMuted: Color(0xFF576E8F),
    primaryAccent: Color(0xFF0B6BCB),
    deepAccent: Color(0xFF08529E),
    ctaGradient: LinearGradient(
      colors: [Color(0xFF1273DE), Color(0xFF0C5DB8)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    ribbonGradient: LinearGradient(
      colors: [Color(0xFF1273DE), Color(0xFF38BDF8), Color(0xFF0EA5E9)],
      stops: [0.0, 0.52, 1.0],
    ),
    haloGlow: Color(0x1F38BDF8),
    haloRing: Color(0x5C0EA5E9),
    successColor: _lightSuccess,
    warningColor: _lightWarning,
    errorColor: _lightError,
    typesetDoneSurface: _lightTypesetSurface,
    typesetDoneBorder: _typesetBorder,
    insideMarkerColor: _insideMarker,
    outsideMarkerColor: _outsideMarker,
    authorMarkerColor: _authorMarker,
  );

  static const MoeflowThemeTokens _azureDark = MoeflowThemeTokens(
    palette: MoeflowPaletteId.azure,
    brightness: Brightness.dark,
    canvas: Color(0xFF0D1524),
    surface: Color(0xFF131F33),
    elevated: Color(0xFF1A2942),
    overlaySurface: Color(0xFF1A2942),
    componentMuted: Color(0xFF1A2942),
    componentHover: Color(0xFF223554),
    componentSelected: Color(0xFF163354),
    border: Color(0xFF2B4166),
    borderStrong: Color(0xFF436291),
    focusRing: Color(0xFF38BDF8),
    textPrimary: Color(0xFFEDF4FC),
    textSecondary: Color(0xFFB6CAE6),
    textMuted: Color(0xFF8CA5C7),
    primaryAccent: Color(0xFF5CC8FF),
    deepAccent: Color(0xFF85D7FF),
    ctaGradient: LinearGradient(
      colors: [Color(0xFF1675D6), Color(0xFF0E63BD)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    ribbonGradient: LinearGradient(
      colors: [Color(0xFF1675D6), Color(0xFF38BDF8), Color(0xFF85D7FF)],
      stops: [0.0, 0.52, 1.0],
    ),
    haloGlow: Color(0x1A38BDF8),
    haloRing: Color(0x575CC8FF),
    successColor: _darkSuccess,
    warningColor: _darkWarning,
    errorColor: _darkError,
    typesetDoneSurface: _darkTypesetSurface,
    typesetDoneBorder: _typesetBorder,
    insideMarkerColor: _insideMarker,
    outsideMarkerColor: _outsideMarker,
    authorMarkerColor: _authorMarker,
  );

  static const MoeflowThemeTokens _sparkleShowerLight = MoeflowThemeTokens(
    palette: MoeflowPaletteId.sparkleShower,
    brightness: Brightness.light,
    canvas: Color(0xFFF3FBF8),
    surface: Color(0xFFFFFFFF),
    elevated: Color(0xFFE8F8F2),
    overlaySurface: Color(0xFFFFFFFF),
    componentMuted: Color(0xFFE8F8F2),
    componentHover: Color(0xFFDAF3EA),
    componentSelected: Color(0xFFE6F9F3),
    border: Color(0xFFBCE4D6),
    borderStrong: Color(0xFF86C7B2),
    focusRing: Color(0xFF009985),
    textPrimary: Color(0xFF0E221E),
    textSecondary: Color(0xFF355750),
    textMuted: Color(0xFF4B6E66),
    primaryAccent: Color(0xFF007D6C),
    deepAccent: Color(0xFF006154),
    ctaGradient: LinearGradient(
      colors: [Color(0xFF008573), Color(0xFF006B5D)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    ribbonGradient: LinearGradient(
      colors: [
        Color(0xFF25B07C),
        Color(0xFF00AB95),
        Color(0xFFBFFE40),
        Color(0xFFFFB800),
      ],
      stops: [0.0, 0.36, 0.72, 1.0],
    ),
    haloGlow: Color(0x38BFFE40),
    haloRing: Color(0x6B25B07C),
    successColor: _lightSuccess,
    warningColor: _lightWarning,
    errorColor: _lightError,
    typesetDoneSurface: _lightTypesetSurface,
    typesetDoneBorder: _typesetBorder,
    insideMarkerColor: _insideMarker,
    outsideMarkerColor: _outsideMarker,
    authorMarkerColor: _authorMarker,
  );

  static const MoeflowThemeTokens _sparkleShowerDark = MoeflowThemeTokens(
    palette: MoeflowPaletteId.sparkleShower,
    brightness: Brightness.dark,
    canvas: Color(0xFF0C1717),
    surface: Color(0xFF122221),
    elevated: Color(0xFF192E2D),
    overlaySurface: Color(0xFF192E2D),
    componentMuted: Color(0xFF192E2D),
    componentHover: Color(0xFF213C3A),
    componentSelected: Color(0xFF143834),
    border: Color(0xFF2A4946),
    borderStrong: Color(0xFF3F6B66),
    focusRing: Color(0xFF5AE7D9),
    textPrimary: Color(0xFFECFAF6),
    textSecondary: Color(0xFFB4DBD3),
    textMuted: Color(0xFF87B8AE),
    primaryAccent: Color(0xFF5AE7D9),
    deepAccent: Color(0xFFBFFE40),
    ctaGradient: LinearGradient(
      colors: [Color(0xFF008573), Color(0xFF006D5E)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    ribbonGradient: LinearGradient(
      colors: [
        Color(0xFF25B07C),
        Color(0xFF5AE7D9),
        Color(0xFFBFFE40),
        Color(0xFFFFEE06),
      ],
      stops: [0.0, 0.40, 0.76, 1.0],
    ),
    haloGlow: Color(0x1FBFFE40),
    haloRing: Color(0x5CBFFE40),
    successColor: _darkSuccess,
    warningColor: _darkWarning,
    errorColor: _darkError,
    typesetDoneSurface: _darkTypesetSurface,
    typesetDoneBorder: _typesetBorder,
    insideMarkerColor: _insideMarker,
    outsideMarkerColor: _outsideMarker,
    authorMarkerColor: _authorMarker,
  );

  static const MoeflowThemeTokens _zinraiLight = MoeflowThemeTokens(
    palette: MoeflowPaletteId.zinrai,
    brightness: Brightness.light,
    canvas: Color(0xFFF8F5FC),
    surface: Color(0xFFFFFFFF),
    elevated: Color(0xFFF2ECF9),
    overlaySurface: Color(0xFFFFFFFF),
    componentMuted: Color(0xFFF2ECF9),
    componentHover: Color(0xFFEAE0F6),
    componentSelected: Color(0xFFF5EBFF),
    border: Color(0xFFD9CBEB),
    borderStrong: Color(0xFFB69ED6),
    focusRing: Color(0xFF008DA0),
    textPrimary: Color(0xFF1D1033),
    textSecondary: Color(0xFF4E3D6B),
    textMuted: Color(0xFF6B588A),
    primaryAccent: Color(0xFF9B00E3),
    deepAccent: Color(0xFF5B0E99),
    ctaGradient: LinearGradient(
      colors: [Color(0xFFBA00BA), Color(0xFF9B00E3)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    ribbonGradient: _zinraiPrismRibbon,
    haloGlow: Color(0x296FDBFD),
    haloRing: Color(0x5C00DAE2),
    successColor: _lightSuccess,
    warningColor: _lightWarning,
    errorColor: _lightError,
    typesetDoneSurface: _lightTypesetSurface,
    typesetDoneBorder: _typesetBorder,
    insideMarkerColor: _insideMarker,
    outsideMarkerColor: _outsideMarker,
    authorMarkerColor: _authorMarker,
  );

  static const MoeflowThemeTokens _zinraiDark = MoeflowThemeTokens(
    palette: MoeflowPaletteId.zinrai,
    brightness: Brightness.dark,
    canvas: Color(0xFF0D0918),
    surface: Color(0xFF151026),
    elevated: Color(0xFF1E1736),
    overlaySurface: Color(0xFF1E1736),
    componentMuted: Color(0xFF1E1736),
    componentHover: Color(0xFF281F47),
    componentSelected: Color(0xFF2B143D),
    border: Color(0xFF332854),
    borderStrong: Color(0xFF4E3D7A),
    focusRing: Color(0xFF00DAE2),
    textPrimary: Color(0xFFF3EEFB),
    textSecondary: Color(0xFFC8BADF),
    textMuted: Color(0xFF9E8DBB),
    primaryAccent: Color(0xFFF677E2),
    deepAccent: Color(0xFFD0A7FF),
    ctaGradient: LinearGradient(
      colors: [Color(0xFFBA00BA), Color(0xFF9B00E3)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    ribbonGradient: _zinraiPrismRibbon,
    haloGlow: Color(0x1F00DAE2),
    haloRing: Color(0x5C00DAE2),
    successColor: _darkSuccess,
    warningColor: _darkWarning,
    errorColor: _darkError,
    typesetDoneSurface: _darkTypesetSurface,
    typesetDoneBorder: _typesetBorder,
    insideMarkerColor: _insideMarker,
    outsideMarkerColor: _outsideMarker,
    authorMarkerColor: _authorMarker,
  );
}
