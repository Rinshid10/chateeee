import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_theme.dart';
import 'app_avatar.dart';

/// Two-line list row (Figma `list-two-line`) used by the chat list and the
/// contacts list: avatar, name, a second line, and optional time and badge.
class TwoLineTile extends StatelessWidget {
  const TwoLineTile({
    super.key,
    required this.name,
    required this.subtitle,
    required this.onTap,
    this.avatarUrl,
    this.isOnline = false,
    this.subtitleColor,
    this.subtitleLeading,
    this.time,
    this.highlightTime = false,
    this.unreadCount = 0,
    this.showDivider = true,
  });

  final String name;
  final String subtitle;
  final VoidCallback? onTap;
  final String? avatarUrl;
  final bool isOnline;
  final Color? subtitleColor;

  /// Small widget before the second line, e.g. a read tick.
  final Widget? subtitleLeading;
  final String? time;

  /// Draws the time in the accent colour (conversation has unread messages).
  final bool highlightTime;
  final int unreadCount;

  /// Hairline above the row; off for the first row in a list.
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showDivider)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Divider(),
          ),
        Padding(
          // The row's ink extends 8px past the 16px content margin.
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.md,
              ),
              child: Row(
                children: [
                  AppAvatar(
                    name: name,
                    imageUrl: avatarUrl,
                    isOnline: isOnline,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                style: text.titleMedium,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (time != null) ...[
                              const SizedBox(width: AppSpacing.sm),
                              Text(
                                time!,
                                style: text.labelSmall?.copyWith(
                                  color: highlightTime
                                      ? colors.accent
                                      : colors.textSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Row(
                          children: [
                            if (subtitleLeading != null) ...[
                              subtitleLeading!,
                              const SizedBox(width: AppSpacing.xs),
                            ],
                            Expanded(
                              child: Text(
                                subtitle,
                                style: text.bodyLarge?.copyWith(
                                  color: subtitleColor ?? colors.textSecondary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (unreadCount > 0) ...[
                              const SizedBox(width: AppSpacing.sm),
                              UnreadBadge(count: unreadCount),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Pill with the number of unread messages.
class UnreadBadge extends StatelessWidget {
  const UnreadBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: '$count unread',
      child: Container(
        height: 20,
        constraints: const BoxConstraints(minWidth: 20),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.primary,
          borderRadius: BorderRadius.circular(AppRadius.full),
        ),
        child: ExcludeSemantics(
          child: Text(
            count > 99 ? '99+' : '$count',
            style: context.text.labelSmall?.copyWith(color: colors.onPrimary),
          ),
        ),
      ),
    );
  }
}

/// The design's double-tick: accent when read, muted when only delivered.
class ReadTick extends StatelessWidget {
  const ReadTick({super.key, required this.isRead, this.size = 16});

  final bool isRead;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SvgPicture.asset(
      isRead ? 'assets/icons/read.svg' : 'assets/icons/delivered.svg',
      width: size,
      height: size,
      semanticsLabel: isRead ? 'Read' : 'Delivered',
      // The asset colour is replaced so it follows the active theme.
      colorFilter: ColorFilter.mode(
        isRead ? colors.accent : colors.textSecondary,
        BlendMode.srcIn,
      ),
    );
  }
}
