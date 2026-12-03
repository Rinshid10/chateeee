import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/models/chat_message.dart';
import '../../../core/models/profile.dart';
import '../../../core/supabase/supabase_providers.dart';
import '../../chats/data/chats_repository.dart';
import '../data/messages_repository.dart';

@immutable
class ConversationState {
  const ConversationState({
    required this.messages,
    required this.hasMore,
    this.other,
    this.otherLastReadAt,
    this.isLoadingMore = false,
    this.isOtherTyping = false,
  });

  /// Oldest first.
  final List<ChatMessage> messages;
  final bool hasMore;
  final Profile? other;
  final DateTime? otherLastReadAt;
  final bool isLoadingMore;
  final bool isOtherTyping;

  /// Whether the other person has read [message] (one of ours).
  bool isRead(ChatMessage message) {
    final readAt = otherLastReadAt;
    return message.status == MessageStatus.sent &&
        readAt != null &&
        !readAt.isBefore(message.createdAt);
  }

  ConversationState copyWith({
    List<ChatMessage>? messages,
    bool? hasMore,
    DateTime? otherLastReadAt,
    bool? isLoadingMore,
    bool? isOtherTyping,
  }) {
    return ConversationState(
      messages: messages ?? this.messages,
      hasMore: hasMore ?? this.hasMore,
      other: other,
      otherLastReadAt: otherLastReadAt ?? this.otherLastReadAt,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isOtherTyping: isOtherTyping ?? this.isOtherTyping,
    );
  }
}

final conversationProvider = AsyncNotifierProvider.autoDispose
    .family<ConversationController, ConversationState, String>(
      ConversationController.new,
    );

/// State for one open conversation: paginated history, live messages,
/// optimistic sending, read receipts and typing. Everything Realtime is torn
/// down when the screen is left.
class ConversationController extends AsyncNotifier<ConversationState> {
  ConversationController(this.conversationId);

  final String conversationId;

  static const _uuid = Uuid();
  static const _typingTimeout = Duration(seconds: 4);
  static const _typingThrottle = Duration(seconds: 2);

  late String _userId;
  RealtimeChannel? _channel;
  Timer? _otherTypingTimer;
  Timer? _stopTypingTimer;
  DateTime? _lastTypingSentAt;
  bool _sentTyping = false;

  MessagesRepository get _messages => ref.read(messagesRepositoryProvider);

  @override
  Future<ConversationState> build() async {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) {
      return const ConversationState(messages: [], hasMore: false);
    }
    _userId = userId;

    final repository = ref.watch(messagesRepositoryProvider);

    final channel = repository.subscribe(
      conversationId: conversationId,
      onMessage: _onRemoteMessage,
      onRead: _onRead,
      onTyping: _onTyping,
    );
    _channel = channel;
    ref.onDispose(() {
      _otherTypingTimer?.cancel();
      _stopTypingTimer?.cancel();
      _channel = null;
      unawaited(repository.unsubscribe(channel));
    });

    final results = await Future.wait([
      repository.fetchPage(conversationId: conversationId),
      repository.fetchOtherParticipant(
        conversationId: conversationId,
        currentUserId: userId,
      ),
    ]);
    final page = results[0] as List<ChatMessage>;
    final other = results[1] as OtherParticipant?;

    unawaited(markRead());

    return ConversationState(
      messages: page,
      hasMore: page.length >= MessagesRepository.pageSize,
      other: other?.profile,
      otherLastReadAt: other?.lastReadAt,
    );
  }

  // ---------------------------------------------------------------- history

  /// Loads the next older page. Safe to call repeatedly while scrolling.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        !current.hasMore ||
        current.isLoadingMore ||
        current.messages.isEmpty) {
      return;
    }

    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final oldest = current.messages
          .firstWhere(
            (m) => m.status == MessageStatus.sent,
            orElse: () => current.messages.first,
          )
          .createdAt;
      final page = await _messages.fetchPage(
        conversationId: conversationId,
        before: oldest,
      );
      if (!ref.mounted) return;
      final latest = state.value ?? current;
      final known = {for (final m in latest.messages) m.id};
      state = AsyncData(
        latest.copyWith(
          messages: [
            ...page.where((m) => !known.contains(m.id)),
            ...latest.messages,
          ],
          hasMore: page.length >= MessagesRepository.pageSize,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      if (!ref.mounted) return;
      final latest = state.value ?? current;
      state = AsyncData(latest.copyWith(isLoadingMore: false));
      rethrow;
    }
  }

  // ---------------------------------------------------------------- sending

  /// Shows the message immediately, then confirms it with the saved row.
  Future<void> sendText(String text) async {
    final content = text.trim();
    if (content.isEmpty || state.value == null) return;

    final message = ChatMessage(
      id: _uuid.v4(),
      conversationId: conversationId,
      senderId: _userId,
      content: content,
      createdAt: DateTime.now(),
      status: MessageStatus.sending,
    );
    _upsert(message);
    setTyping(false);
    await _deliver(message);
  }

  /// Uploads an image, then sends it as a message.
  Future<void> sendImage({
    required Uint8List bytes,
    required String extension,
    String? contentType,
  }) async {
    if (state.value == null) return;
    final id = _uuid.v4();
    final path = await _messages.uploadAttachment(
      conversationId: conversationId,
      fileId: id,
      bytes: bytes,
      extension: extension,
      contentType: contentType,
    );
    if (!ref.mounted) return;

    final message = ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: _userId,
      content: '',
      attachmentUrl: path,
      createdAt: DateTime.now(),
      status: MessageStatus.sending,
    );
    _upsert(message);
    await _deliver(message);
  }

  /// Tries again to send a message that failed.
  Future<void> retry(String messageId) async {
    final failed = state.value?.messages
        .where((m) => m.id == messageId && m.status == MessageStatus.failed)
        .firstOrNull;
    if (failed == null) return;
    final message = failed.copyWith(status: MessageStatus.sending);
    _upsert(message);
    await _deliver(message);
  }

  Future<void> _deliver(ChatMessage message) async {
    try {
      final saved = await _messages.send(message);
      if (ref.mounted) _upsert(saved);
    } on PostgrestException catch (error) {
      // 23505: the row already exists, i.e. an earlier attempt did succeed.
      if (!ref.mounted) return;
      _upsert(
        message.copyWith(
          status: error.code == '23505'
              ? MessageStatus.sent
              : MessageStatus.failed,
        ),
      );
    } catch (_) {
      if (ref.mounted) _upsert(message.copyWith(status: MessageStatus.failed));
    }
  }

  // --------------------------------------------------------------- realtime

  void _onRemoteMessage(ChatMessage message) {
    if (!ref.mounted) return;
    _upsert(message);
    if (message.senderId != _userId) {
      _setOtherTyping(false);
      unawaited(markRead());
    }
  }

  void _onRead(String userId, DateTime lastReadAt) {
    if (!ref.mounted || userId == _userId) return;
    final current = state.value;
    if (current == null) return;
    state = AsyncData(current.copyWith(otherLastReadAt: lastReadAt));
  }

  void _onTyping(String userId, bool isTyping) {
    if (!ref.mounted || userId == _userId) return;
    _setOtherTyping(isTyping);
  }

  void _setOtherTyping(bool isTyping) {
    _otherTypingTimer?.cancel();
    if (isTyping) {
      // Clear the indicator if the "stopped typing" event never arrives.
      _otherTypingTimer = Timer(_typingTimeout, () => _setOtherTyping(false));
    }
    final current = state.value;
    if (current == null || current.isOtherTyping == isTyping) return;
    state = AsyncData(current.copyWith(isOtherTyping: isTyping));
  }

  /// Tells the other person whether we are typing. Throttled, and a "stopped"
  /// event is sent automatically after a pause.
  void setTyping(bool isTyping) {
    final channel = _channel;
    if (channel == null) return;

    _stopTypingTimer?.cancel();
    if (isTyping) {
      _stopTypingTimer = Timer(_typingTimeout, () => setTyping(false));
      final last = _lastTypingSentAt;
      final now = DateTime.now();
      if (_sentTyping &&
          last != null &&
          now.difference(last) < _typingThrottle) {
        return;
      }
      _lastTypingSentAt = now;
    } else if (!_sentTyping) {
      return;
    }

    _sentTyping = isTyping;
    unawaited(
      _messages
          .sendTyping(channel: channel, userId: _userId, isTyping: isTyping)
          .catchError((Object _) {}),
    );
  }

  /// Moves our `last_read_at` forward so the sender sees a read receipt.
  Future<void> markRead() async {
    try {
      await ref.read(chatsRepositoryProvider).markRead(conversationId);
    } catch (_) {
      // Not critical; it is retried when the next message arrives.
    }
  }

  // ------------------------------------------------------------------ utils

  /// Adds [message], or replaces the copy with the same id, keeping order.
  void _upsert(ChatMessage message) {
    final current = state.value;
    if (current == null) return;

    final messages = [...current.messages];
    final index = messages.indexWhere((m) => m.id == message.id);
    if (index >= 0) {
      // Never downgrade a confirmed message back to "sending".
      if (messages[index].status == MessageStatus.sent &&
          message.status != MessageStatus.sent) {
        return;
      }
      messages[index] = message;
    } else {
      messages.add(message);
    }
    messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    state = AsyncData(current.copyWith(messages: messages));
  }
}
