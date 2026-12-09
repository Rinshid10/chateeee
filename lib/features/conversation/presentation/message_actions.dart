import 'package:flutter/material.dart';

import '../../../core/models/chat_message.dart';
import '../../../core/theme/app_theme.dart';

enum MessageAction { reply, copy, edit, delete }

/// What can be done with [message]. Only the sender can edit (text only) or
/// delete, and nothing can be done with a deleted message.
List<MessageAction> messageActionsFor(
  ChatMessage message, {
  required bool isMine,
}) {
  if (message.isDeleted) return const [];
  final sent = message.status == MessageStatus.sent;
  final hasText = message.content.trim().isNotEmpty;
  return [
    if (sent) MessageAction.reply,
    if (hasText) MessageAction.copy,
    if (isMine && sent && hasText && !message.hasAttachment) MessageAction.edit,
    if (isMine) MessageAction.delete,
  ];
}

/// Bottom sheet shown when a message is held. Returns the chosen action.
Future<MessageAction?> showMessageActions(
  BuildContext context,
  List<MessageAction> actions,
) {
  return showModalBottomSheet<MessageAction>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    backgroundColor: context.colors.surface,
    builder: (context) {
      final colors = context.colors;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final action in actions)
                ListTile(
                  leading: Icon(
                    switch (action) {
                      MessageAction.reply => Icons.reply,
                      MessageAction.copy => Icons.copy_outlined,
                      MessageAction.edit => Icons.edit_outlined,
                      MessageAction.delete => Icons.delete_outline,
                    },
                    color: action == MessageAction.delete
                        ? colors.error
                        : colors.textPrimary,
                  ),
                  title: Text(
                    switch (action) {
                      MessageAction.reply => 'Reply',
                      MessageAction.copy => 'Copy',
                      MessageAction.edit => 'Edit',
                      MessageAction.delete => 'Delete',
                    },
                    style: context.text.bodyLarge?.copyWith(
                      color: action == MessageAction.delete
                          ? colors.error
                          : colors.textPrimary,
                    ),
                  ),
                  onTap: () => Navigator.of(context).pop(action),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// Asks before deleting. True when confirmed.
Future<bool> confirmDeleteMessage(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete message?'),
      content: const Text(
        'It will be deleted for both of you. This cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text('Delete', style: TextStyle(color: context.colors.error)),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Lets a message be dragged sideways (towards the middle of the screen) to
/// reply to it; a reply arrow appears behind it.
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({
    super.key,
    required this.child,
    required this.onReply,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback onReply;
  final bool enabled;

  /// Distance at which letting go starts a reply.
  static const trigger = 56.0;
  static const _limit = 80.0;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply>
    with SingleTickerProviderStateMixin {
  // Runs the offset back to zero when the finger lifts.
  late final AnimationController _back;

  double _offset = 0;
  double _from = 0;

  @override
  void initState() {
    super.initState();
    _back = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addListener(() => setState(() => _offset = _from * (1 - _back.value)));
  }

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _update(DragUpdateDetails details) {
    final next = (_offset + details.delta.dx).clamp(0.0, SwipeToReply._limit);
    if (next != _offset) setState(() => _offset = next);
  }

  void _end([DragEndDetails? _]) {
    if (_offset >= SwipeToReply.trigger) widget.onReply();
    _from = _offset;
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final progress = (_offset / SwipeToReply.trigger).clamp(0.0, 1.0);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _back.stop(),
      onHorizontalDragUpdate: _update,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: _end,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_offset > 0)
            Opacity(
              opacity: progress,
              child: Transform.scale(
                scale: 0.6 + 0.4 * progress,
                child: Icon(Icons.reply, color: context.colors.textSecondary),
              ),
            ),
          Transform.translate(offset: Offset(_offset, 0), child: widget.child),
        ],
      ),
    );
  }
}
