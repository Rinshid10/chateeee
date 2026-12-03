import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/conversation_summary.dart';
import '../../../core/supabase/supabase_providers.dart';
import '../data/chats_repository.dart';

final chatListProvider =
    AsyncNotifierProvider.autoDispose<
      ChatListController,
      List<ConversationSummary>
    >(ChatListController.new);

/// Loads the chat list and keeps it live: any new message or read-state
/// change triggers a (debounced) refetch. The Realtime channel is removed
/// when the provider is disposed.
class ChatListController extends AsyncNotifier<List<ConversationSummary>> {
  Timer? _debounce;

  @override
  Future<List<ConversationSummary>> build() async {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) return const [];

    final repository = ref.watch(chatsRepositoryProvider);
    final channel = repository.subscribeToChanges(
      userId: userId,
      onChange: _scheduleRefresh,
    );
    ref.onDispose(() {
      _debounce?.cancel();
      unawaited(repository.unsubscribe(channel));
    });

    return repository.fetchConversations();
  }

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      unawaited(refresh(silent: true));
    });
  }

  /// Reloads the list. A silent refresh keeps showing the current rows and
  /// ignores failures; otherwise errors are surfaced to the screen.
  Future<void> refresh({bool silent = false}) async {
    try {
      final rows = await ref.read(chatsRepositoryProvider).fetchConversations();
      if (ref.mounted) state = AsyncData(rows);
    } catch (error, stack) {
      if (!ref.mounted) return;
      if (!silent || !state.hasValue) state = AsyncError(error, stack);
    }
  }

  /// Clears the unread badge straight away when a conversation is opened.
  void markReadLocally(String conversationId) {
    final rows = state.value;
    if (rows == null) return;
    state = AsyncData([
      for (final row in rows)
        if (row.conversationId == conversationId && row.unreadCount > 0)
          ConversationSummary(
            conversationId: row.conversationId,
            lastMessageAt: row.lastMessageAt,
            other: row.other,
            otherLastReadAt: row.otherLastReadAt,
            lastMessageContent: row.lastMessageContent,
            lastMessageSenderId: row.lastMessageSenderId,
            lastMessageAttachmentUrl: row.lastMessageAttachmentUrl,
            lastMessageCreatedAt: row.lastMessageCreatedAt,
            unreadCount: 0,
          )
        else
          row,
    ]);
  }
}
