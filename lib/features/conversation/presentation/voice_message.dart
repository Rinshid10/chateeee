import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/error_messages.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../application/voice_playback_controller.dart';
import '../data/messages_repository.dart';

/// A voice message inside a bubble: play/pause, progress and length.
class VoiceMessage extends ConsumerWidget {
  const VoiceMessage({super.key, required this.path, required this.isMine});

  /// Storage path of the recording.
  final String path;
  final bool isMine;

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(voicePlaybackProvider.notifier)
          .toggle(
            path,
            () => ref.read(messagesRepositoryProvider).attachmentUrl(path),
          );
    } catch (error) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          friendlyError(error, fallback: "Couldn't play that voice message."),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    // Only rebuild for this message's own playback.
    final playback = ref.watch(
      voicePlaybackProvider.select(
        (s) => s.path == path ? s : const VoicePlaybackState(),
      ),
    );
    final active = playback.path == path;
    final length = voiceLengthFromPath(path);

    final foreground = isMine ? colors.onPrimary : colors.textPrimary;
    final button = isMine ? colors.onPrimary : colors.primary;
    final onButton = isMine ? colors.primary : colors.onPrimary;

    double progress = 0;
    if (active && length != null && length.inMilliseconds > 0) {
      progress = (playback.position.inMilliseconds / length.inMilliseconds)
          .clamp(0.0, 1.0);
    }
    final clock = active ? playback.position : (length ?? Duration.zero);

    return SizedBox(
      width: 220,
      child: Row(
        children: [
          Semantics(
            button: true,
            label: playback.playing
                ? 'Pause voice message'
                : 'Play voice message',
            child: Material(
              color: button,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _toggle(context, ref),
                child: SizedBox.square(
                  dimension: 40,
                  child: Icon(
                    playback.playing ? Icons.pause : Icons.play_arrow,
                    color: onButton,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.full),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                color: foreground,
                backgroundColor: foreground.withValues(alpha: 0.3),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            active || length != null ? formatClock(clock) : 'Voice',
            style: context.text.labelSmall?.copyWith(color: foreground),
          ),
        ],
      ),
    );
  }
}
