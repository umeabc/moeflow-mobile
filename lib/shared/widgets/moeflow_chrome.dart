import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:moeflow_mobile/core/theme/moeflow_palette.dart';

bool _isZhLocale(String localeCode) =>
    localeCode.trim().toLowerCase().startsWith('zh');

/// Elevated surface card with crisp 1px borders, optional prism top ribbon,
/// typeset-completed green highlight, and selection focus ring.
class MoeflowPrismCard extends StatelessWidget {
  const MoeflowPrismCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
    this.onLongPress,
    this.showTopRibbon = false,
    this.isTypesetCompleted = false,
    this.isSelected = false,
    this.borderRadius = 16,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool showTopRibbon;
  final bool isTypesetCompleted;
  final bool isSelected;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    final radius = BorderRadius.circular(borderRadius);

    final Color backgroundColor = isTypesetCompleted
        ? tokens.typesetDoneSurface
        : isSelected
            ? tokens.componentSelected
            : tokens.surface;

    final Color borderColor = isTypesetCompleted
        ? tokens.typesetDoneBorder
        : isSelected
            ? tokens.focusRing
            : tokens.border;

    final double borderWidth =
        (isTypesetCompleted || isSelected) ? 1.5 : 1.0;

    final List<BoxShadow>? shadows = isTypesetCompleted
        ? [
            BoxShadow(
              color: tokens.typesetDoneBorder.withValues(alpha: 0.28),
              blurRadius: 0,
              spreadRadius: 1.5,
            ),
          ]
        : isSelected
            ? [
                BoxShadow(
                  color: tokens.focusRing.withValues(alpha: 0.16),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null;

    Widget cardBody = Padding(padding: padding, child: child);

    if (showTopRibbon) {
      cardBody = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 3.5,
            decoration: BoxDecoration(gradient: tokens.ribbonGradient),
          ),
          cardBody,
        ],
      );
    }

    if (onTap != null || onLongPress != null) {
      cardBody = InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: radius,
        splashColor: tokens.primaryAccent.withValues(alpha: 0.12),
        highlightColor: tokens.componentHover.withValues(alpha: 0.55),
        child: cardBody,
      );
    }

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: radius,
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow: shadows,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          math.max(0, borderRadius - borderWidth),
        ),
        child: Material(
          color: Colors.transparent,
          child: cardBody,
        ),
      ),
    );
  }
}

/// Jewel-toned primary CTA button using [MoeflowThemeTokens.ctaGradient] paired
/// with crisp `#FFFFFF` foreground text (>= 4.5:1 WCAG AA contrast).
class MoeflowGradientButton extends StatelessWidget {
  const MoeflowGradientButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.isLoading = false,
    this.expanded = false,
    this.compact = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool expanded;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    final bool enabled = onPressed != null && !isLoading;
    final bool showActiveGradient = onPressed != null || isLoading;
    final double minHeight = compact ? 40 : 48;
    final double radiusValue = compact ? 10 : 12;
    final borderRadius = BorderRadius.circular(radiusValue);

    final Color foregroundColor =
        showActiveGradient ? Colors.white : tokens.textMuted;

    final Widget content = Row(
      mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (isLoading) ...[
          SizedBox(
            width: compact ? 15 : 18,
            height: compact ? 15 : 18,
            child: const CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
          const SizedBox(width: 10),
        ] else if (icon != null) ...[
          Icon(icon, size: compact ? 17 : 19, color: foregroundColor),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: foregroundColor,
              fontSize: compact ? 13.5 : 15,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ],
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: minHeight,
          minWidth: expanded ? double.infinity : 48,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: showActiveGradient ? tokens.ctaGradient : null,
            color: showActiveGradient ? null : tokens.componentMuted,
            borderRadius: borderRadius,
            border: showActiveGradient
                ? null
                : Border.all(color: tokens.border, width: 1),
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: tokens.ctaGradient.colors.first.withValues(
                        alpha: tokens.isDark ? 0.36 : 0.26,
                      ),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: borderRadius,
            child: InkWell(
              onTap: enabled ? onPressed : null,
              borderRadius: borderRadius,
              splashColor: Colors.white.withValues(alpha: 0.18),
              highlightColor: Colors.white.withValues(alpha: 0.10),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 14 : 20,
                  vertical: compact ? 9 : 12,
                ),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ambient scaffold backdrop featuring soft radial [MoeflowThemeTokens.haloGlow]
/// washes and concentric [MoeflowThemeTokens.haloRing] geometry inspired by
/// `iroha16-fix17` `Login.tsx`.
class MoeflowHaloScaffold extends StatelessWidget {
  const MoeflowHaloScaffold({
    super.key,
    required this.child,
    this.topRightAction,
    this.appBar,
    this.scrollable = false,
  });

  final Widget child;
  final Widget? topRightAction;
  final PreferredSizeWidget? appBar;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);

    Widget bodyContent = scrollable
        ? SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: child,
          )
        : child;

    bodyContent = SafeArea(
      top: appBar == null,
      child: bodyContent,
    );

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: appBar,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _MoeflowHaloPainter(tokens: tokens),
                ),
              ),
            ),
          ),
          bodyContent,
          if (topRightAction != null)
            Positioned(
              top: 0,
              right: 0,
              child: SafeArea(
                top: appBar == null,
                bottom: false,
                left: false,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12, right: 16),
                  child: topRightAction!,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MoeflowHaloPainter extends CustomPainter {
  const _MoeflowHaloPainter({required this.tokens});

  final MoeflowThemeTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }

    final shortest = math.min(size.width, size.height);
    final topAnchor = Offset(size.width * 0.22, size.height * 0.18);
    final bottomAnchor = Offset(size.width * 0.84, size.height * 0.82);

    // Top-left ambient halo wash.
    final topGlowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          tokens.haloGlow,
          tokens.haloGlow.withValues(alpha: 0),
        ],
      ).createShader(
        Rect.fromCircle(center: topAnchor, radius: shortest * 0.68),
      );
    canvas.drawCircle(topAnchor, shortest * 0.68, topGlowPaint);

    // Bottom-right subtle brand tint wash.
    final bottomTint = tokens.primaryAccent.withValues(
      alpha: tokens.isDark ? 0.10 : 0.08,
    );
    final bottomGlowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          bottomTint,
          bottomTint.withValues(alpha: 0),
        ],
      ).createShader(
        Rect.fromCircle(center: bottomAnchor, radius: shortest * 0.64),
      );
    canvas.drawCircle(bottomAnchor, shortest * 0.64, bottomGlowPaint);

    // Concentric halo rings echoing Login__HaloRing / Login__HaloRing2.
    final ringCenter = Offset(size.width * 0.5, size.height * 0.24);
    final outerRadius = math.min(shortest * 0.44, 210.0);
    final innerRadius = outerRadius * 0.84;
    final coreRadius = outerRadius * 0.68;

    final outerRingPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = tokens.primaryAccent.withValues(
        alpha: tokens.isDark ? 0.20 : 0.16,
      );
    canvas.drawCircle(ringCenter, outerRadius, outerRingPaint);

    final innerRingPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = tokens.haloRing.withValues(alpha: tokens.isDark ? 0.42 : 0.36);
    canvas.drawCircle(ringCenter, innerRadius, innerRingPaint);

    final coreRingPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = tokens.deepAccent.withValues(
        alpha: tokens.isDark ? 0.16 : 0.10,
      );
    canvas.drawCircle(ringCenter, coreRadius, coreRingPaint);
  }

  @override
  bool shouldRepaint(covariant _MoeflowHaloPainter oldDelegate) {
    return oldDelegate.tokens != tokens;
  }
}

/// Compact pill displaying one of MoeFlow's 4 collaboration workflow modes
/// (`翻嵌` / `翻校嵌` / `翻嵌作` / `翻校嵌作`).
class ProjectModeBadge extends StatelessWidget {
  const ProjectModeBadge({
    super.key,
    required this.withProofread,
    required this.withAuthor,
    required this.localeCode,
    this.compact = false,
  });

  final bool withProofread;
  final bool withAuthor;
  final String localeCode;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    final mode = ProjectWorkflowMode.fromFlags(
      withProofread: withProofread,
      withAuthor: withAuthor,
    );
    final fg = tokens.modeBadgeForeground(mode);
    final bg = tokens.modeBadgeBackground(mode);
    final border = tokens.modeBadgeBorder(mode);

    return Tooltip(
      message: mode.fullLabel(localeCode),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 7 : 9,
          vertical: compact ? 2.5 : 4,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(compact ? 6 : 8),
          border: Border.all(color: border, width: 1),
        ),
        child: Text(
          mode.shortLabel(localeCode),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: fg,
            fontSize: compact ? 11 : 12,
            fontWeight: FontWeight.w600,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}

/// Displays `irohamod`'s signature role rows (`翻译`, optional `校对`, `嵌字`,
/// optional `原作者`) with 顿号-split collaborator pills or `'—'`.
class RoleAttributionList extends StatelessWidget {
  const RoleAttributionList({
    super.key,
    required this.translator,
    required this.proofreader,
    required this.typesetter,
    required this.originalAuthor,
    this.withProofread = true,
    this.withAuthor = false,
    this.localeCode = 'zh-CN',
    this.onEditTap,
  });

  final String translator;
  final String proofreader;
  final String typesetter;
  final String originalAuthor;
  final bool withProofread;
  final bool withAuthor;
  final String localeCode;
  final VoidCallback? onEditTap;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    final isZh = _isZhLocale(localeCode);

    final rows = <_RoleEntry>[
      _RoleEntry(
        icon: Icons.translate_rounded,
        label: isZh ? '翻译' : 'TL',
        rawValue: translator,
        accent: tokens.primaryAccent,
      ),
      if (withProofread)
        _RoleEntry(
          icon: Icons.fact_check_outlined,
          label: isZh ? '校对' : 'PR',
          rawValue: proofreader,
          accent: tokens.focusRing,
        ),
      _RoleEntry(
        icon: Icons.layers_outlined,
        label: isZh ? '嵌字' : 'TS',
        rawValue: typesetter,
        accent: tokens.successColor,
      ),
      if (withAuthor)
        _RoleEntry(
          icon: Icons.draw_outlined,
          label: isZh ? '原作者' : 'Author',
          rawValue: originalAuthor,
          accent: tokens.authorMarkerColor,
        ),
    ];

    final listColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _RoleAttributionRow(entry: rows[i], tokens: tokens),
        ],
      ],
    );

    if (onEditTap == null) {
      return listColumn;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: listColumn),
        const SizedBox(width: 4),
        IconButton(
          onPressed: onEditTap,
          tooltip: isZh ? '编辑署名' : 'Edit credits',
          icon: Icon(
            Icons.edit_outlined,
            size: 20,
            color: tokens.textSecondary,
          ),
          style: IconButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: tokens.elevated,
            side: BorderSide(color: tokens.border, width: 1),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ],
    );
  }
}

class _RoleEntry {
  const _RoleEntry({
    required this.icon,
    required this.label,
    required this.rawValue,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final String rawValue;
  final Color accent;
}

class _RoleAttributionRow extends StatelessWidget {
  const _RoleAttributionRow({
    required this.entry,
    required this.tokens,
  });

  final _RoleEntry entry;
  final MoeflowThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    final collaborators = entry.rawValue
        .split('、')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: entry.accent.withValues(alpha: tokens.isDark ? 0.16 : 0.10),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: entry.accent.withValues(
                alpha: tokens.isDark ? 0.34 : 0.24,
              ),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(entry.icon, size: 13, color: entry.accent),
              const SizedBox(width: 4),
              Text(
                entry.label,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: collaborators.isEmpty
              ? Text(
                  '—',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                )
              : Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final name in collaborators)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.elevated,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: tokens.border, width: 1),
                        ),
                        child: Text(
                          name,
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Centered empty or error state view using palette semantic tokens.
class MoeflowEmptyOrErrorView extends StatelessWidget {
  const MoeflowEmptyOrErrorView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.isError = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    final Color accentColor = isError
        ? tokens.errorColor
        : (tokens.isDark ? tokens.primaryAccent : tokens.deepAccent);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isError
                      ? tokens.errorColor.withValues(
                          alpha: tokens.isDark ? 0.16 : 0.10,
                        )
                      : tokens.componentSelected,
                  border: Border.all(
                    color: isError
                        ? tokens.errorColor.withValues(alpha: 0.35)
                        : tokens.border,
                    width: 1.5,
                  ),
                ),
                child: Icon(icon, size: 32, color: accentColor),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (message != null && message!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                MoeflowGradientButton(
                  label: actionLabel!,
                  icon: isError ? Icons.refresh_rounded : null,
                  onPressed: onAction,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
