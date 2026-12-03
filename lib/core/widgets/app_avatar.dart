import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// Circular avatar with an optional online dot.
///
/// Shows the image when there is one, otherwise the person's initials on the
/// placeholder colour from the design.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.size = AppSizes.avatarMd,
    this.isOnline = false,
    this.ringColor,
  });

  final String name;
  final String? imageUrl;
  final double size;
  final bool isOnline;

  /// Colour of the ring around the online dot; defaults to the background.
  final Color? ringColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final url = imageUrl;
    final hasImage = url != null && url.isNotEmpty;

    final placeholder = Center(
      child: Text(
        initialsOf(name),
        style: context.text.titleMedium?.copyWith(
          color: colors.textSecondary,
          fontSize: size * 0.34,
          height: 1,
        ),
      ),
    );

    // 12px dot on a 48px avatar, 10px on the 40px header avatar.
    final dot = size >= AppSizes.avatarMd ? 12.0 : 10.0;

    return Semantics(
      label: isOnline ? '$name, online' : name,
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: ClipOval(
                child: ColoredBox(
                  color: colors.surfaceContainer,
                  child: hasImage
                      ? Image.network(
                          url,
                          fit: BoxFit.cover,
                          // Decode near the displayed size to save memory.
                          cacheWidth: (size * 3).round(),
                          errorBuilder: (_, _, _) => placeholder,
                          frameBuilder: (_, child, frame, sync) =>
                              AnimatedOpacity(
                                opacity: sync || frame != null ? 1 : 0,
                                duration: const Duration(milliseconds: 200),
                                child: child,
                              ),
                        )
                      : placeholder,
                ),
              ),
            ),
            if (isOnline)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(
                    color: colors.online,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: ringColor ?? colors.background,
                      width: 2,
                      strokeAlign: BorderSide.strokeAlignInside,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
