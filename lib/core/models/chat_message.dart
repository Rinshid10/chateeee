import 'package:flutter/foundation.dart';

enum MessageStatus { sending, sent, failed }

const _voiceExtensions = {'m4a', 'aac', 'mp4', 'webm', 'ogg', 'opus', 'wav'};

/// Voice messages are stored like photos; the file type tells them apart.
bool isVoiceAttachment(String? path) {
  if (path == null) return false;
  final dot = path.lastIndexOf('.');
  return dot >= 0 &&
      _voiceExtensions.contains(path.substring(dot + 1).toLowerCase());
}

/// File name (without extension) for a voice message. The length is kept in
/// the name because browser recordings do not store it inside the file.
String voiceFileId(String messageId, Duration length) =>
    '$messageId-${length.inMilliseconds}ms';

/// Length of a voice message, read back from its file name.
Duration? voiceLengthFromPath(String path) {
  final match = RegExp(r'-(\d+)ms\.[A-Za-z0-9]+$').firstMatch(path);
  final ms = match == null ? null : int.tryParse(match.group(1)!);
  return ms == null ? null : Duration(milliseconds: ms);
}

@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.content,
    required this.createdAt,
    this.attachmentUrl,
    this.editedAt,
    this.deletedAt,
    this.replyToId,
    this.status = MessageStatus.sent,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String,
      conversationId: json['conversation_id'] as String,
      senderId: json['sender_id'] as String,
      content: (json['content'] as String?) ?? '',
      attachmentUrl: json['attachment_url'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      editedAt: DateTime.tryParse(
        (json['edited_at'] as String?) ?? '',
      )?.toLocal(),
      deletedAt: DateTime.tryParse(
        (json['deleted_at'] as String?) ?? '',
      )?.toLocal(),
      replyToId: json['reply_to_id'] as String?,
    );
  }

  final String id;
  final String conversationId;
  final String senderId;
  final String content;

  /// Storage path of the attachment inside the `chat-attachments` bucket.
  final String? attachmentUrl;
  final DateTime createdAt;

  /// When the sender last changed the text; null if never.
  final DateTime? editedAt;

  /// When the sender deleted the message; null if it is still there.
  final DateTime? deletedAt;

  /// Id of the message this one replies to.
  final String? replyToId;
  final MessageStatus status;

  bool get isDeleted => deletedAt != null;
  bool get isEdited => editedAt != null && !isDeleted;

  bool get hasAttachment =>
      !isDeleted && attachmentUrl != null && attachmentUrl!.isNotEmpty;

  /// Whether the attachment is a voice message rather than a photo.
  bool get isVoice => hasAttachment && isVoiceAttachment(attachmentUrl);

  /// One line describing the message, for reply quotes.
  String get summary {
    if (isDeleted) return 'Message deleted';
    if (content.trim().isNotEmpty) return content.trim();
    if (isVoice) return 'Voice message';
    if (hasAttachment) return 'Photo';
    return '';
  }

  ChatMessage copyWith({
    MessageStatus? status,
    DateTime? createdAt,
    String? content,
    DateTime? editedAt,
  }) {
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      content: content ?? this.content,
      attachmentUrl: attachmentUrl,
      createdAt: createdAt ?? this.createdAt,
      editedAt: editedAt ?? this.editedAt,
      deletedAt: deletedAt,
      replyToId: replyToId,
      status: status ?? this.status,
    );
  }

  /// How the message looks once its sender has deleted it.
  ChatMessage asDeleted() {
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      content: 'Message deleted',
      createdAt: createdAt,
      deletedAt: DateTime.now(),
      replyToId: replyToId,
      status: status,
    );
  }
}
