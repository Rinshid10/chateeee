import 'package:flutter/foundation.dart';

import 'chat_message.dart';
import 'profile.dart';

/// One row of the chat list.
@immutable
class ConversationSummary {
  const ConversationSummary({
    required this.conversationId,
    required this.lastMessageAt,
    required this.other,
    required this.lastMessageContent,
    required this.lastMessageSenderId,
    required this.unreadCount,
    this.otherLastReadAt,
    this.lastMessageAttachmentUrl,
    this.lastMessageCreatedAt,
  });

  factory ConversationSummary.fromJson(Map<String, dynamic> json) {
    DateTime? date(String key) =>
        DateTime.tryParse((json[key] as String?) ?? '')?.toLocal();

    return ConversationSummary(
      conversationId: json['conversation_id'] as String,
      lastMessageAt: date('last_message_at') ?? DateTime.now(),
      other: Profile(
        id: json['other_user_id'] as String,
        name: (json['other_name'] as String?) ?? '',
        avatarUrl: json['other_avatar_url'] as String?,
        about: (json['other_about'] as String?) ?? '',
        lastSeen: date('other_last_seen'),
      ),
      otherLastReadAt: date('other_last_read_at'),
      lastMessageContent: (json['last_message_content'] as String?) ?? '',
      lastMessageSenderId: (json['last_message_sender_id'] as String?) ?? '',
      lastMessageAttachmentUrl: json['last_message_attachment_url'] as String?,
      lastMessageCreatedAt: date('last_message_created_at'),
      unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
    );
  }

  final String conversationId;
  final DateTime lastMessageAt;
  final Profile other;
  final DateTime? otherLastReadAt;
  final String lastMessageContent;
  final String lastMessageSenderId;
  final String? lastMessageAttachmentUrl;
  final DateTime? lastMessageCreatedAt;
  final int unreadCount;

  /// Text shown under the name in the chat list.
  String get preview {
    if (lastMessageContent.trim().isNotEmpty) return lastMessageContent.trim();
    if (isVoiceAttachment(lastMessageAttachmentUrl)) return 'Voice message';
    if (lastMessageAttachmentUrl != null) return 'Photo';
    return '';
  }

  /// Whether the other person has read the last message (when it is ours).
  bool get lastMessageReadByOther {
    final sentAt = lastMessageCreatedAt;
    final readAt = otherLastReadAt;
    if (sentAt == null || readAt == null) return false;
    return !readAt.isBefore(sentAt);
  }
}
