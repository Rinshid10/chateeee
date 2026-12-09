import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'app_scaffold_parts.dart';
import 'message_bubble.dart';

/// Bottom bar of a conversation: attach, message field, send. With
/// [onRecordStart] set, the send button is a microphone while the field is
/// empty, and the bar turns into a recording strip while [recordingSince] is
/// set.
class MessageInputBar extends StatelessWidget {
  const MessageInputBar({
    super.key,
    required this.controller,
    required this.onSend,
    required this.onAttach,
    this.onChanged,
    this.isAttaching = false,
    this.enabled = true,
    this.onRecordStart,
    this.onRecordCancel,
    this.onRecordSend,
    this.recordingSince,
    this.contextTitle,
    this.focusNode,
    this.contextText,
    this.onContextCancel,
  });

  final TextEditingController controller;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final ValueChanged<String>? onChanged;

  /// Shows a spinner on the attach button while a file uploads.
  final bool isAttaching;
  final bool enabled;

  /// Starts a voice message. Leave null to hide the microphone.
  final VoidCallback? onRecordStart;
  final VoidCallback? onRecordCancel;
  final VoidCallback? onRecordSend;

  /// When the current voice recording started; null when not recording.
  final DateTime? recordingSince;

  /// Strip above the field while replying to or editing a message: a title
  /// ("Replying to Liam", "Edit message") and the message's text.
  final String? contextTitle;
  final FocusNode? focusNode;
  final String? contextText;
  final VoidCallback? onContextCancel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final since = recordingSince;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outline)),
      ),
      child: SafeArea(
        top: false,
        child: ContentWidth(
          shrinkWrap: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (contextTitle != null && since == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: ReplyQuote(
                            author: contextTitle!,
                            text: contextText ?? '',
                          ),
                        ),
                        SizedBox.square(
                          dimension: AppSizes.control,
                          child: IconButton(
                            tooltip: 'Cancel',
                            onPressed: onContextCancel,
                            icon: Icon(
                              Icons.close,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                since != null
                    ? _recordingRow(context, since)
                    : _composeRow(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _recordingRow(BuildContext context, DateTime since) {
    final colors = context.colors;
    return Row(
      children: [
        SizedBox.square(
          dimension: AppSizes.control,
          child: IconButton(
            tooltip: 'Discard recording',
            onPressed: onRecordCancel,
            icon: Icon(Icons.delete_outline, color: colors.error),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Container(
            height: AppSizes.control,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: colors.surfaceContainer,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: _RecordingStatus(since: since),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        _ActionButton(
          label: 'Send voice message',
          icon: Icons.send_outlined,
          onTap: onRecordSend,
        ),
      ],
    );
  }

  Widget _composeRow(BuildContext context) {
    final colors = context.colors;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide.none,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        SizedBox.square(
          dimension: AppSizes.control,
          child: isAttaching
              ? const Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                )
              : IconButton(
                  tooltip: 'Attach a photo',
                  onPressed: enabled ? onAttach : null,
                  icon: Icon(Icons.attach_file, color: colors.textSecondary),
                ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          // With a hardware keyboard Enter sends and Shift+Enter adds a
          // line; on-screen keyboards are not affected.
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (node, event) {
              final isEnter =
                  event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.numpadEnter;
              if (!isEnter || HardwareKeyboard.instance.isShiftPressed) {
                return KeyEventResult.ignored;
              }
              if (event is KeyDownEvent && controller.text.trim().isNotEmpty) {
                onSend();
              }
              return KeyEventResult.handled;
            },
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              enabled: enabled,
              onChanged: onChanged,
              minLines: 1,
              maxLines: 5,
              maxLength: 4000,
              textCapitalization: TextCapitalization.sentences,
              keyboardType: TextInputType.multiline,
              style: context.text.bodyLarge,
              decoration: InputDecoration(
                hintText: 'Message',
                counterText: '',
                isDense: true,
                fillColor: colors.surfaceContainer,
                constraints: const BoxConstraints(minHeight: AppSizes.control),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                border: border,
                enabledBorder: border,
                focusedBorder: border,
                disabledBorder: border,
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final hasText = controller.text.trim().isNotEmpty;
            if (!hasText && onRecordStart != null) {
              return _ActionButton(
                label: 'Record a voice message',
                icon: Icons.mic_none,
                onTap: enabled && !isAttaching ? onRecordStart : null,
              );
            }
            return _ActionButton(
              label: 'Send message',
              icon: Icons.send_outlined,
              onTap: enabled && hasText ? onSend : null,
            );
          },
        ),
      ],
    );
  }
}

/// The filled square button at the end of the bar; dimmed when [onTap] is
/// null.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: onTap == null ? 0.5 : 1,
          child: Material(
            color: colors.primary,
            borderRadius: BorderRadius.circular(AppRadius.md),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox.square(
                dimension: AppSizes.control,
                child: Icon(icon, size: 22, color: colors.onPrimary),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Blinking dot, running clock and a short label while recording.
class _RecordingStatus extends StatefulWidget {
  const _RecordingStatus({required this.since});

  final DateTime since;

  @override
  State<_RecordingStatus> createState() => _RecordingStatusState();
}

class _RecordingStatusState extends State<_RecordingStatus> {
  late final Timer _timer = Timer.periodic(
    const Duration(milliseconds: 500),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _timer; // Start ticking.
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final elapsed = DateTime.now().difference(widget.since);
    final clock = formatClock(elapsed);
    // The dot is bright for half of every second.
    final bright = elapsed.inMilliseconds % 1000 < 500;

    return Semantics(
      label: 'Recording, $clock',
      liveRegion: false,
      child: ExcludeSemantics(
        child: Row(
          children: [
            AnimatedOpacity(
              duration: const Duration(milliseconds: 300),
              opacity: bright ? 1 : 0.3,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: colors.error,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(clock, style: context.text.bodyLarge),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'Recording…',
                style: context.text.labelLarge?.copyWith(
                  color: colors.textSecondary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
