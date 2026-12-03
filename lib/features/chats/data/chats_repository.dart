import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/conversation_summary.dart';
import '../../../core/supabase/supabase_providers.dart';

final chatsRepositoryProvider = Provider<ChatsRepository>(
  (ref) => ChatsRepository(ref.watch(supabaseProvider)),
);

class ChatsRepository {
  ChatsRepository(this._client);

  final SupabaseClient _client;

  /// Conversations for the signed-in user, newest first.
  Future<List<ConversationSummary>> fetchConversations() async {
    final rows = await _client.rpc('get_my_conversations') as List<dynamic>;
    return rows
        .map(
          (row) => ConversationSummary.fromJson(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList();
  }

  /// Returns the id of the 1:1 conversation with [otherUserId], creating it
  /// only if one does not exist yet.
  Future<String> getOrCreateDirectConversation(String otherUserId) async {
    final id = await _client.rpc(
      'get_or_create_direct_conversation',
      params: {'p_other_user_id': otherUserId},
    );
    return id as String;
  }

  Future<void> markRead(String conversationId) {
    return _client.rpc(
      'mark_conversation_read',
      params: {'p_conversation_id': conversationId},
    );
  }

  /// Subscribes to everything that can change the chat list. Row Level
  /// Security means only the user's own conversations are delivered.
  RealtimeChannel subscribeToChanges({
    required String userId,
    required void Function() onChange,
  }) {
    return _client
        .channel('chat-list:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'conversations',
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'conversation_participants',
          callback: (_) => onChange(),
        )
        .subscribe();
  }

  Future<void> unsubscribe(RealtimeChannel channel) {
    return _client.removeChannel(channel);
  }
}
