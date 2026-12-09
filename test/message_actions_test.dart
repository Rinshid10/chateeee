import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lestsschatee/core/models/chat_message.dart';
import 'package:lestsschatee/core/models/profile.dart';
import 'package:lestsschatee/core/supabase/supabase_providers.dart';
import 'package:lestsschatee/core/theme/app_theme.dart';
import 'package:lestsschatee/core/widgets/message_bubble.dart';
import 'package:lestsschatee/core/widgets/message_input_bar.dart';
import 'package:lestsschatee/features/conversation/application/conversation_controller.dart';
import 'package:lestsschatee/features/conversation/data/messages_repository.dart';
import 'package:lestsschatee/features/conversation/presentation/message_actions.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

ChatMessage _message(
  String id, {
  String sender = 'me',
  String content = 'Hello',
  String? attachment,
  String? replyTo,
  int minute = 0,
}) => ChatMessage(
  id: id,
  conversationId: 'c',
  senderId: sender,
  content: content,
  attachmentUrl: attachment,
  replyToId: replyTo,
  createdAt: DateTime(2026, 1, 1, 9, minute),
);

class _FakeRepository implements MessagesRepository {
  _FakeRepository(this.page);

  final List<ChatMessage> page;
  final sent = <ChatMessage>[];
  final older = <String, ChatMessage>{};
  bool fail = false;
  void Function(ChatMessage)? onChanged;

  @override
  Future<List<ChatMessage>> fetchPage({
    required String conversationId,
    DateTime? before,
  }) async => page;

  @override
  Future<OtherParticipant?> fetchOtherParticipant({
    required String conversationId,
    required String currentUserId,
  }) async => const OtherParticipant(
    profile: Profile(id: 'liam', name: 'Liam'),
    lastReadAt: null,
  );

  @override
  Future<ChatMessage> send(ChatMessage message) async {
    sent.add(message);
    return message.copyWith(status: MessageStatus.sent);
  }

  @override
  Future<ChatMessage> editMessage(String messageId, String content) async {
    if (fail) throw Exception('refused');
    return _message(
      messageId,
      content: content,
    ).copyWith(editedAt: DateTime(2026, 1, 1, 10));
  }

  @override
  Future<ChatMessage> deleteMessage(String messageId) async {
    if (fail) throw Exception('refused');
    return _message(messageId).asDeleted();
  }

  @override
  Future<List<ChatMessage>> fetchByIds(List<String> ids) async => [
    for (final id in ids)
      if (older[id] != null) older[id]!,
  ];

  @override
  RealtimeChannel subscribe({
    required String conversationId,
    required void Function(ChatMessage message) onMessage,
    required void Function(ChatMessage message) onMessageChanged,
    required void Function(String userId, DateTime lastReadAt) onRead,
    required void Function(String userId, bool isTyping) onTyping,
  }) {
    onChanged = onMessageChanged;
    return _FakeChannel();
  }

  @override
  Future<void> unsubscribe(RealtimeChannel channel) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeChannel implements RealtimeChannel {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

Future<(ProviderContainer, ConversationController, _FakeRepository)> _open(
  List<ChatMessage> page,
) async {
  final repository = _FakeRepository(page);
  final container = ProviderContainer(
    overrides: [
      currentUserIdProvider.overrideWithValue('me'),
      messagesRepositoryProvider.overrideWithValue(repository),
    ],
  );
  addTearDown(container.dispose);
  container.listen(conversationProvider('c'), (_, _) {});
  await container.read(conversationProvider('c').future);
  await Future<void>.delayed(const Duration(milliseconds: 10));
  return (
    container,
    container.read(conversationProvider('c').notifier),
    repository,
  );
}

void main() {
  setUpAll(() => AppTheme.useSystemFont = true);

  test('only the sender can edit or delete; deleted messages do nothing', () {
    final mine = _message('a');
    expect(messageActionsFor(mine, isMine: true), [
      MessageAction.reply,
      MessageAction.copy,
      MessageAction.edit,
      MessageAction.delete,
    ]);
    expect(messageActionsFor(mine, isMine: false), [
      MessageAction.reply,
      MessageAction.copy,
    ]);
    // A photo can be deleted but has no text to edit or copy.
    expect(
      messageActionsFor(
        _message('p', content: '', attachment: 'c/p.jpg'),
        isMine: true,
      ),
      [MessageAction.reply, MessageAction.delete],
    );
    expect(messageActionsFor(mine.asDeleted(), isMine: true), isEmpty);
    // Never sent: nothing to reply to or edit on the server.
    expect(
      messageActionsFor(
        mine.copyWith(status: MessageStatus.failed),
        isMine: true,
      ),
      [MessageAction.copy, MessageAction.delete],
    );
  });

  test('editing shows at once and is undone if the server refuses', () async {
    final (container, controller, repository) = await _open([_message('a')]);
    ChatMessage first() =>
        container.read(conversationProvider('c')).value!.messages.first;

    await controller.editMessage('a', '  Hello there ');
    expect(first().content, 'Hello there');
    expect(first().isEdited, isTrue);

    repository.fail = true;
    await expectLater(controller.editMessage('a', 'Nope'), throwsException);
    expect(first().content, 'Hello there');
  });

  test('deleting empties the message for both people', () async {
    final (container, controller, repository) = await _open([
      _message('a'),
      _message('b', sender: 'liam', minute: 1),
    ]);
    ConversationState state() =>
        container.read(conversationProvider('c')).value!;

    controller.setReplyingTo(state().messages.first);
    await controller.deleteMessage('a');
    expect(state().messages.first.isDeleted, isTrue);
    expect(state().messages.first.summary, 'Message deleted');
    expect(state().replyingTo, isNull, reason: 'cannot reply to it any more');

    // The other person deleting theirs arrives as a change.
    repository.onChanged!(_message('b', sender: 'liam', minute: 1).asDeleted());
    expect(state().messages.last.isDeleted, isTrue);
    expect(state().messages.length, 2);

    // A change to a message that is not loaded is not added out of order.
    repository.onChanged!(_message('zzz', content: 'old'));
    expect(state().messages.length, 2);
  });

  test('a reply carries the original and clears the reply bar', () async {
    final (container, controller, repository) = await _open([
      _message('a', sender: 'liam'),
      _message('r', replyTo: 'old', minute: 1),
    ]);
    ConversationState state() =>
        container.read(conversationProvider('c')).value!;

    controller.setReplyingTo(state().messages.first);
    await controller.sendText('Sure');
    expect(repository.sent.single.replyToId, 'a');
    expect(state().replyingTo, isNull);
    expect(state().quotedFor(state().messages.last)?.id, 'a');

    // 'old' is not on the loaded page, so nothing to quote yet.
    expect(state().quotedFor(state().messages[1]), isNull);
    repository.older['old'] = _message('old', content: 'From last week');
    repository.onChanged!(_message('r', replyTo: 'old', minute: 1));
    controller.setReplyingTo(null);
    await controller.sendText('Again');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  });

  for (final size in const [Size(320, 568), Size(430, 932)]) {
    testWidgets('bubble shows quote, edited and deleted states ($size)', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final edited = _message(
        'a',
        content: 'A fairly long reply that wraps onto a second line easily',
        replyTo: 'x',
      ).copyWith(editedAt: DateTime(2026, 1, 1, 10));
      var held = 0;
      var replied = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SwipeToReply(
                  onReply: () => replied++,
                  child: MessageBubble(
                    message: edited,
                    isMine: true,
                    isRead: true,
                    onLongPress: () => held++,
                    quote: const ReplyQuote(
                      author: 'Liam With A Very Long Name Indeed To Clip',
                      text:
                          'The original message, which is also quite long '
                          'and should be cut off after two lines at most',
                      onPrimary: true,
                    ),
                  ),
                ),
                MessageBubble(
                  message: _message('d', sender: 'liam').asDeleted(),
                  isMine: false,
                  isRead: false,
                ),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Edited'), findsOneWidget);
      expect(find.text('This message was deleted'), findsOneWidget);
      expect(find.textContaining('The original message'), findsOneWidget);

      await tester.longPress(find.textContaining('A fairly long reply'));
      expect(held, 1);

      // A short drag does nothing; a long one starts a reply.
      await tester.drag(
        find.textContaining('A fairly long reply'),
        const Offset(30, 0),
      );
      await tester.pumpAndSettle();
      expect(replied, 0);
      await tester.drag(
        find.textContaining('A fairly long reply'),
        const Offset(120, 0),
      );
      await tester.pumpAndSettle();
      expect(replied, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the menu lists the actions and returns the choice', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    MessageAction? chosen;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => chosen = await showMessageActions(
                context,
                MessageAction.values,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    for (final label in ['Reply', 'Copy', 'Edit', 'Delete']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(chosen, MessageAction.edit);
  });

  testWidgets('the input bar shows what is being replied to', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var cancelled = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Column(
            children: [
              const Spacer(),
              MessageInputBar(
                controller: controller,
                onSend: () {},
                onAttach: () {},
                contextTitle: 'Replying to Liam',
                contextText: 'See you at nine then, by the main entrance?',
                onContextCancel: () => cancelled++,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Replying to Liam'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Cancel'));
    expect(cancelled, 1);
  });
}
