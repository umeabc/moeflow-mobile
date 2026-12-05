import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/moeflow_image_cache.dart';
import '../../core/theme/moeflow_palette.dart';

/// Displays a user or team avatar image from URL when available, falling back
/// cleanly to a monogram [CircleAvatar] when unset or offline.
class MoeflowAvatar extends StatelessWidget {
  const MoeflowAvatar({
    super.key,
    required this.name,
    required this.resolvedAvatarUrl,
    this.radius = 22,
    this.fontSize,
  });

  final String name;
  final String resolvedAvatarUrl;
  final double radius;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    final initial = (name.trim().isNotEmpty ? name.trim().characters.first : 'M').toUpperCase();
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: tokens.componentSelected,
      child: Text(
        initial,
        style: TextStyle(
          color: tokens.primaryAccent,
          fontSize: fontSize ?? (radius * 0.78),
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    if (resolvedAvatarUrl.isEmpty) {
      return fallback;
    }

    final size = radius * 2;
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: CachedNetworkImage(
          cacheManager: MoeflowImageCacheManager.instance,
          imageUrl: resolvedAvatarUrl,
          fit: BoxFit.cover,
          placeholder: (_, _) => fallback,
          errorWidget: (_, _, _) => fallback,
        ),
      ),
    );
  }
}
