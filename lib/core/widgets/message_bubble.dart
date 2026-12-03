import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../models/chat_message.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'two_line_tile.dart';

/// One message: the bubble, and underneath it the time and delivery state.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.isRead,
    this.attachment,
    this.onRetry,
  });

  final ChatMessage message;
  final bool isMine;

  /// Whether the other person has read this message (only used when mine).
  final bool isRead;

  /// Widget for the attachment, if the message has one.
  final Widget? attachment;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    final failed = message.status == MessageStatus.failed;

    final bubble = Container(
      // Received bubbles have a 1px border, so 17/9 there equals 16/8 here.
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isMine ? colors.primary : colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: isMine
            ? null
            : Border.all(
                color: colors.outline,
                strokeAlign: BorderSide.strokeAlignOutside,
              ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (attachment != null)
            Padding(
              padding: EdgeInsets.only(
                top: 4,
                bottom: message.content.isEmpty ? 4 : 8,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md - 4),
                child: attachment,
              ),
            ),
          if (message.content.isNotEmpty)
            Text(
              message.content,
              style: text.bodyLarge?.copyWith(
                color: isMine ? colors.onPrimary : colors.textPrimary,
              ),
            ),
        ],
      ),
    );

    final Widget meta;
    if (failed) {
      meta = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Symbols.error, size: 14, color: colors.error),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              'Not sent. Tap to retry',
              style: text.labelSmall?.copyWith(color: colors.error),
            ),
          ),
        ],
      );
    } else {
      meta = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatTime(message.createdAt),
            style: text.labelSmall?.copyWith(color: colors.textSecondary),
          ),
          if (isMine) ...[
            const SizedBox(width: AppSpacing.xs),
            if (message.status == MessageStatus.sending)
              Icon(Symbols.schedule, size: 14, color: colors.textSecondary)
            else
              ReadTick(isRead: isRead, size: 14),
          ],
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            // 312px in the design; scales down on narrow phones.
            maxWidth: math.min(
              AppSizes.maxBubbleWidth,
              constraints.maxWidth * 0.82,
            ),
          ),
          child: GestureDetector(
            onTap: failed ? onRetry : null,
            child: Opacity(
              opacity: message.status == MessageStatus.sending ? 0.75 : 1,
              child: Column(
                crossAxisAlignment: isMine
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  bubble,
                  const SizedBox(height: AppSpacing.xs),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                    ),
                    child: meta,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Centered pill with the day ("Today") between groups of messages.
class DateChip extends StatelessWidget {
  const DateChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: colors.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.full),
        ),
        child: Text(
          label,
          style: context.text.labelSmall?.copyWith(color: colors.textSecondary),
        ),
      ),
    );
  }
}

/// Three pulsing dots in a bubble with a "Typing..." label.
class TypingIndicator extends StatefulWidget {
  const TypingIndicator({super.key, required this.name});

  final String name;

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Semantics(
      label: '${widget.name} is typing',
      liveRegion: true,
      child: ExcludeSemantics(
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              // Same height as a one-line bubble's text.
              constraints: const BoxConstraints(minHeight: 24),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: colors.outline,
                  strokeAlign: BorderSide.strokeAlignOutside,
                ),
              ),
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Opacity(
                        opacity: _opacity(i),
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: colors.textSecondary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              'Typing...',
              style: context.text.labelSmall?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Each dot cycles between the design's 50% and 100%, one after another.
  double _opacity(int index) {
    final phase = (_controller.value - index / 3) % 1.0;
    final wave = 0.5 + 0.5 * math.cos(phase * 2 * math.pi);
    return 0.5 + 0.5 * wave;
  }
}
