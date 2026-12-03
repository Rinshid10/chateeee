import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/errors/error_messages.dart';
import '../../../core/models/conversation_summary.dart';
import '../../../core/presence/online_users_controller.dart';
import '../../../core/router/app_router.dart';
import '../../../core/supabase/supabase_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_scaffold_parts.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/tab_header.dart';
import '../../../core/widgets/two_line_tile.dart';
import '../application/chat_list_controller.dart';

class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chats = ref.watch(chatListProvider);
    final colors = context.colors;

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        tooltip: 'New chat',
        onPressed: () => context.go(Routes.contacts),
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        elevation: 3,
        highlightElevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: const Icon(Symbols.edit_square),
      ),
      body: SafeArea(
        bottom: false,
        child: ContentWidth(
          child: Column(
            children: [
              TabHeader(
                title: 'Chats',
                searchController: _search,
                searchHint: 'Search conversations',
                onSearchChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: switch (chats) {
                    AsyncData(:final value) => _ChatList(
                      key: const ValueKey('list'),
                      chats: value,
                      query: _query,
                    ),
                    AsyncError(:final error) => MessageView.error(
                      key: const ValueKey('error'),
                      title: "Couldn't load your chats",
                      message: friendlyError(error),
                      onRetry: () => ref.invalidate(chatListProvider),
                    ),
                    _ => const LoadingView(key: ValueKey('loading')),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatList extends ConsumerWidget {
  const _ChatList({super.key, required this.chats, required this.query});

  final List<ConversationSummary> chats;
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myId = ref.watch(currentUserIdProvider);

    Future<void> refresh() =>
        ref.read(chatListProvider.notifier).refresh(silent: true);

    if (chats.isEmpty) {
      return RefreshIndicator(
        onRefresh: refresh,
        child: MessageView.empty(
          icon: Symbols.chat_bubble,
          title: 'No conversations yet',
          message: 'Find someone in Contacts and say hello.',
          actionLabel: 'Start a chat',
          onAction: () => context.go(Routes.contacts),
        ),
      );
    }

    final visible = query.isEmpty
        ? chats
        : chats
              .where(
                (c) =>
                    c.other.displayName.toLowerCase().contains(query) ||
                    c.preview.toLowerCase().contains(query),
              )
              .toList();

    if (visible.isEmpty) {
      return const MessageView.empty(
        icon: Symbols.search_off,
        title: 'No matches',
        message: 'Try a different name or word.',
      );
    }

    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView.builder(
        // Leaves room for the floating button under the last row.
        padding: const EdgeInsets.only(bottom: 88),
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: visible.length,
        itemBuilder: (context, index) {
          final chat = visible[index];
          final mine = chat.lastMessageSenderId == myId;
          final unread = chat.unreadCount > 0;

          return TwoLineTile(
            key: ValueKey(chat.conversationId),
            showDivider: index > 0,
            name: chat.other.displayName,
            avatarUrl: chat.other.avatarUrl,
            isOnline: ref.watch(isUserOnlineProvider(chat.other.id)),
            time: formatChatListTime(chat.lastMessageAt),
            highlightTime: unread,
            unreadCount: chat.unreadCount,
            subtitle: chat.preview,
            subtitleColor: unread ? context.colors.textPrimary : null,
            subtitleLeading: mine
                ? ReadTick(isRead: chat.lastMessageReadByOther)
                : null,
            onTap: () {
              ref
                  .read(chatListProvider.notifier)
                  .markReadLocally(chat.conversationId);
              context.push(
                Routes.conversation(chat.conversationId),
                extra: chat.other,
              );
            },
          );
        },
      ),
    );
  }
}
