import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/chat_message.dart';
import '../../../core/models/profile.dart';
import '../../../core/supabase/supabase_providers.dart';

final messagesRepositoryProvider = Provider<MessagesRepository>(
  (ref) => MessagesRepository(ref.watch(supabaseProvider)),
);

/// The other person in a 1:1 conversation and how far they have read.
class OtherParticipant {
  const OtherParticipant({required this.profile, required this.lastReadAt});

  final Profile profile;
  final DateTime? lastReadAt;
}

class MessagesRepository {
  MessagesRepository(this._client);

  final SupabaseClient _client;

  static const pageSize = 30;
  static const _attachmentBucket = 'chat-attachments';

  /// One page of messages, oldest first. Pass [before] to load older ones.
  Future<List<ChatMessage>> fetchPage({
    required String conversationId,
    DateTime? before,
  }) async {
    var request = _client
        .from('messages')
        .select()
        .eq('conversation_id', conversationId);
    if (before != null) {
      request = request.lt('created_at', before.toUtc().toIso8601String());
    }
    final rows = await request
        .order('created_at', ascending: false)
        .limit(pageSize);
    return rows.map(ChatMessage.fromJson).toList().reversed.toList();
  }

  /// Inserts a message using the client-generated id so the optimistic copy
  /// can be matched with the saved row.
  Future<ChatMessage> send(ChatMessage message) async {
    final row = await _client
        .from('messages')
        .insert({
          'id': message.id,
          'conversation_id': message.conversationId,
          'sender_id': message.senderId,
          'content': message.content,
          'attachment_url': ?message.attachmentUrl,
          'reply_to_id': ?message.replyToId,
        })
        .select()
        .single();
    return ChatMessage.fromJson(row);
  }

  /// Changes the text of one of our own messages.
  Future<ChatMessage> editMessage(String messageId, String content) async {
    final row = await _client.rpc<dynamic>(
      'edit_message',
      params: {'p_message_id': messageId, 'p_content': content},
    );
    return ChatMessage.fromJson(Map<String, dynamic>.from(row as Map));
  }

  /// Deletes one of our own messages for everyone. The row stays, emptied,
  /// so the other person sees that something was deleted.
  Future<ChatMessage> deleteMessage(String messageId) async {
    final row = await _client.rpc<dynamic>(
      'delete_message',
      params: {'p_message_id': messageId},
    );
    return ChatMessage.fromJson(Map<String, dynamic>.from(row as Map));
  }

  /// Messages by id: used for reply quotes whose original is not loaded.
  Future<List<ChatMessage>> fetchByIds(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final rows = await _client.from('messages').select().inFilter('id', ids);
    return rows.map(ChatMessage.fromJson).toList();
  }

  Future<OtherParticipant?> fetchOtherParticipant({
    required String conversationId,
    required String currentUserId,
  }) async {
    final row = await _client
        .from('conversation_participants')
        .select('last_read_at, profiles(*)')
        .eq('conversation_id', conversationId)
        .neq('user_id', currentUserId)
        .limit(1)
        .maybeSingle();
    if (row == null) return null;
    return OtherParticipant(
      profile: Profile.fromJson(
        Map<String, dynamic>.from(row['profiles'] as Map),
      ),
      lastReadAt: DateTime.tryParse(
        (row['last_read_at'] as String?) ?? '',
      )?.toLocal(),
    );
  }

  /// Uploads a file to `chat-attachments/<conversation id>/…` and returns the
  /// storage path that is saved on the message.
  Future<String> uploadAttachment({
    required String conversationId,
    required String fileId,
    required Uint8List bytes,
    required String extension,
    String? contentType,
  }) async {
    final ext = extension.toLowerCase().replaceAll('.', '');
    final path = '$conversationId/$fileId.${ext.isEmpty ? 'bin' : ext}';
    await _client.storage
        .from(_attachmentBucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType),
        );
    return path;
  }

  /// Short-lived link for a private attachment.
  Future<String> attachmentUrl(String path) {
    return _client.storage.from(_attachmentBucket).createSignedUrl(path, 3600);
  }

  /// Short-lived link that makes the browser save the file instead of
  /// showing it.
  Future<String> attachmentDownloadUrl(String path) async {
    final url = await attachmentUrl(path);
    final name = Uri.encodeQueryComponent(path.split('/').last);
    return '$url${url.contains('?') ? '&' : '?'}download=$name';
  }

  /// One channel per open conversation: new messages and the other person's
  /// read state (database changes) plus typing events (broadcast).
  RealtimeChannel subscribe({
    required String conversationId,
    required void Function(ChatMessage message) onMessage,
    required void Function(ChatMessage message) onMessageChanged,
    required void Function(String userId, DateTime lastReadAt) onRead,
    required void Function(String userId, bool isTyping) onTyping,
  }) {
    final filter = PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'conversation_id',
      value: conversationId,
    );

    return _client
        .channel('conversation:$conversationId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: filter,
          callback: (payload) =>
              onMessage(ChatMessage.fromJson(payload.newRecord)),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'messages',
          filter: filter,
          callback: (payload) =>
              onMessageChanged(ChatMessage.fromJson(payload.newRecord)),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'conversation_participants',
          filter: filter,
          callback: (payload) {
            final userId = payload.newRecord['user_id'] as String?;
            final readAt = DateTime.tryParse(
              (payload.newRecord['last_read_at'] as String?) ?? '',
            );
            if (userId != null && readAt != null) {
              onRead(userId, readAt.toLocal());
            }
          },
        )
        .onBroadcast(
          event: 'typing',
          callback: (payload) {
            final userId = payload['user_id'] as String?;
            if (userId != null) {
              onTyping(userId, payload['typing'] == true);
            }
          },
        )
        .subscribe();
  }

  Future<void> sendTyping({
    required RealtimeChannel channel,
    required String userId,
    required bool isTyping,
  }) async {
    await channel.sendBroadcastMessage(
      event: 'typing',
      payload: {'user_id': userId, 'typing': isTyping},
    );
  }

  Future<void> unsubscribe(RealtimeChannel channel) {
    return _client.removeChannel(channel);
  }
}
