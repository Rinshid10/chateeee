import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../theme/app_theme.dart';
import 'app_scaffold_parts.dart';

/// Bottom bar of a conversation: attach, message field, send.
class MessageInputBar extends StatelessWidget {
  const MessageInputBar({
    super.key,
    required this.controller,
    required this.onSend,
    required this.onAttach,
    this.onChanged,
    this.isAttaching = false,
    this.enabled = true,
  });

  final TextEditingController controller;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final ValueChanged<String>? onChanged;

  /// Shows a spinner on the attach button while a file uploads.
  final bool isAttaching;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide.none,
    );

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
            child: Row(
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
                          icon: Icon(
                            Symbols.attach_file,
                            color: colors.textSecondary,
                          ),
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
                      if (!isEnter ||
                          HardwareKeyboard.instance.isShiftPressed) {
                        return KeyEventResult.ignored;
                      }
                      if (event is KeyDownEvent &&
                          controller.text.trim().isNotEmpty) {
                        onSend();
                      }
                      return KeyEventResult.handled;
                    },
                    child: TextField(
                      controller: controller,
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
                        constraints: const BoxConstraints(
                          minHeight: AppSizes.control,
                        ),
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
                    final canSend =
                        enabled && controller.text.trim().isNotEmpty;
                    return Semantics(
                      button: true,
                      label: 'Send message',
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 150),
                        opacity: canSend ? 1 : 0.5,
                        child: Material(
                          color: colors.primary,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: canSend ? onSend : null,
                            child: SizedBox.square(
                              dimension: AppSizes.control,
                              child: Icon(
                                Symbols.send,
                                size: 22,
                                color: colors.onPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
