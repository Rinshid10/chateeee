import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/errors/error_messages.dart';
import '../../../core/models/profile.dart';
import '../../../core/presence/online_users_controller.dart';
import '../../../core/router/app_router.dart';
import '../../../core/supabase/supabase_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/image_pick.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../core/widgets/app_scaffold_parts.dart';
import '../../../core/widgets/message_bubble.dart';
import '../../../core/widgets/message_input_bar.dart';
import '../../../core/widgets/state_views.dart';
import '../application/conversation_controller.dart';
import '../data/messages_repository.dart';
import 'attachment_viewer.dart';

/// Signed link for a private attachment, cached while the screen is open.
final _attachmentUrlProvider = FutureProvider.autoDispose
    .family<String, String>((ref, path) {
      return ref.watch(messagesRepositoryProvider).attachmentUrl(path);
    });

class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen({
    super.key,
    required this.conversationId,
    this.initialOther,
  });

  final String conversationId;

  /// The other person, when already known, so the header shows immediately.
  final Profile? initialOther;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _openedAt = DateTime.now();

  /// Ids already drawn once, so each new message animates in only one time.
  final _animated = <String>{};
  bool _attaching = false;

  ConversationController get _controller =>
      ref.read(conversationProvider(widget.conversationId).notifier);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  /// The list is reversed, so the far end of the scroll range is the oldest
  /// message; load the next page shortly before reaching it.
  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      unawaited(_controller.loadMore().catchError((Object _) {}));
    }
  }

  void _scrollToNewest() {
    if (!_scroll.hasClients) return;
    unawaited(
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      ),
    );
  }

  void _send() {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    _input.clear();
    unawaited(_controller.sendText(text));
    _scrollToNewest();
  }

  Future<void> _attach() async {
    if (_attaching) return;
    try {
      final image = await pickImageFromGallery();
      if (image == null || !mounted) return;
      setState(() => _attaching = true);
      await _controller.sendImage(
        bytes: image.bytes,
        extension: image.extension,
        contentType: image.contentType,
      );
      _scrollToNewest();
    } catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          friendlyError(error, fallback: "Couldn't send that photo."),
        );
      }
    } finally {
      if (mounted) setState(() => _attaching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = conversationProvider(widget.conversationId);
    final conversation = ref.watch(provider);
    final other = conversation.value?.other ?? widget.initialOther;

    return Scaffold(
      body: Column(
        children: [
          _Header(
            other: other,
            onBack: () =>
                context.canPop() ? context.pop() : context.go(Routes.chats),
          ),
          Expanded(
            child: ContentWidth(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: switch (conversation) {
                  AsyncData(:final value) => _Thread(
                    key: const ValueKey('thread'),
                    state: value,
                    scroll: _scroll,
                    openedAt: _openedAt,
                    animated: _animated,
                    onRetry: (id) => unawaited(_controller.retry(id)),
                  ),
                  AsyncError(:final error) => MessageView.error(
                    key: const ValueKey('error'),
                    title: "Couldn't load this chat",
                    message: friendlyError(error),
                    onRetry: () => ref.invalidate(provider),
                  ),
                  _ => const LoadingView(key: ValueKey('loading')),
                },
              ),
            ),
          ),
          MessageInputBar(
            controller: _input,
            enabled: conversation.hasValue,
            isAttaching: _attaching,
            onSend: _send,
            onAttach: _attach,
            onChanged: (value) => _controller.setTyping(value.isNotEmpty),
          ),
        ],
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.other, required this.onBack});

  final Profile? other;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final person = other;
    final online = person != null && ref.watch(isUserOnlineProvider(person.id));

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.outline)),
      ),
      child: SafeArea(
        bottom: false,
        child: ContentWidth(
          shrinkWrap: true,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Row(
              children: [
                AppBackButton(onPressed: onBack),
                const SizedBox(width: AppSpacing.sm),
                AppAvatar(
                  name: person?.displayName ?? '',
                  imageUrl: person?.avatarUrl,
                  size: AppSizes.avatarHeader,
                  isOnline: online,
                  ringColor: colors.surface,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        person?.displayName ?? '',
                        style: context.text.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (person != null)
                        Text(
                          online ? 'Online' : formatLastSeen(person.lastSeen),
                          style: context.text.labelSmall?.copyWith(
                            color: online
                                ? colors.accent
                                : colors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Thread extends ConsumerWidget {
  const _Thread({
    super.key,
    required this.state,
    required this.scroll,
    required this.openedAt,
    required this.animated,
    required this.onRetry,
  });

  final ConversationState state;
  final ScrollController scroll;
  final DateTime openedAt;
  final Set<String> animated;
  final ValueChanged<String> onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myId = ref.watch(currentUserIdProvider);
    final messages = state.messages;

    if (messages.isEmpty && !state.isOtherTyping) {
      return MessageView.empty(
        icon: Symbols.waving_hand,
        title: 'Say hello',
        message: state.other == null
            ? 'Send a message to start the conversation.'
            : 'Send ${state.other!.displayName} a message to start '
                  'the conversation.',
      );
    }

    // Reversed list: index 0 is the bottom. Order from the bottom up is
    // [typing indicator] [newest … oldest messages] [loading-more spinner].
    final typing = state.isOtherTyping ? 1 : 0;
    final footer = state.hasMore ? 1 : 0;

    return ListView.builder(
      controller: scroll,
      reverse: true,
      padding: const EdgeInsets.all(AppSpacing.md),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: typing + messages.length + footer,
      itemBuilder: (context, index) {
        if (index < typing) {
          return _AppearAnimation(
            key: const ValueKey('typing'),
            animate: true,
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: TypingIndicator(name: state.other?.displayName ?? ''),
            ),
          );
        }

        final i = index - typing;
        if (i >= messages.length) {
          return const Padding(
            padding: EdgeInsets.only(bottom: AppSpacing.md),
            child: SizedBox(height: 28, child: LoadingView()),
          );
        }

        final position = messages.length - 1 - i;
        final message = messages[position];
        final previous = position > 0 ? messages[position - 1] : null;
        final startsDay =
            previous == null ||
            !isSameDay(previous.createdAt, message.createdAt);
        final isMine = message.senderId == myId;

        // Animate only messages that arrive while the screen is open.
        final isNew =
            message.createdAt.isAfter(openedAt) && animated.add(message.id);

        return _AppearAnimation(
          key: ValueKey(message.id),
          animate: isNew,
          alignment: isMine ? Alignment.bottomRight : Alignment.bottomLeft,
          child: Padding(
            padding: EdgeInsets.only(top: position == 0 ? 0 : AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (startsDay)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: DateChip(label: formatDayLabel(message.createdAt)),
                  ),
                MessageBubble(
                  message: message,
                  isMine: isMine,
                  isRead: isMine && state.isRead(message),
                  onRetry: () => onRetry(message.id),
                  attachment: message.hasAttachment
                      ? _AttachmentImage(path: message.attachmentUrl!)
                      : null,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Fades and gently scales a new message into place, once.
class _AppearAnimation extends StatefulWidget {
  const _AppearAnimation({
    super.key,
    required this.animate,
    required this.child,
    this.alignment = Alignment.bottomLeft,
  });

  final bool animate;
  final Widget child;
  final Alignment alignment;

  @override
  State<_AppearAnimation> createState() => _AppearAnimationState();
}

class _AppearAnimationState extends State<_AppearAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: widget.animate ? 0 : 1,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: _curve,
      axisAlignment: -1,
      child: FadeTransition(
        opacity: _curve,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(_curve),
          alignment: widget.alignment,
          child: widget.child,
        ),
      ),
    );
  }
}

class _AttachmentImage extends ConsumerWidget {
  const _AttachmentImage({required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final url = ref.watch(_attachmentUrlProvider(path));

    Widget placeholder(IconData icon) => ColoredBox(
      color: colors.surfaceContainer,
      child: Center(child: Icon(icon, color: colors.textSecondary)),
    );

    // A fixed shape keeps the list from jumping while the photo loads.
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: switch (url) {
        // Tap to open the photo full screen (with a download button).
        AsyncData(:final value) => Semantics(
          button: true,
          label: 'Open photo',
          child: GestureDetector(
            onTap: () =>
                showAttachmentViewer(context, path: path, imageUrl: value),
            child: Hero(
              tag: path,
              child: Image.network(
                value,
                fit: BoxFit.cover,
                semanticLabel: 'Photo',
                errorBuilder: (_, _, _) => placeholder(Symbols.broken_image),
                loadingBuilder: (_, child, progress) =>
                    progress == null ? child : placeholder(Symbols.image),
              ),
            ),
          ),
        ),
        AsyncError() => placeholder(Symbols.broken_image),
        _ => placeholder(Symbols.image),
      },
    );
  }
}
