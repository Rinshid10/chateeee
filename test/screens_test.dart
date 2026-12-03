import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lestsschatee/core/models/chat_message.dart';
import 'package:lestsschatee/core/models/conversation_summary.dart';
import 'package:lestsschatee/core/models/profile.dart';
import 'package:lestsschatee/core/presence/online_users_controller.dart';
import 'package:lestsschatee/core/supabase/supabase_providers.dart';
import 'package:lestsschatee/core/theme/app_theme.dart';
import 'package:lestsschatee/core/widgets/app_scaffold_parts.dart';
import 'package:lestsschatee/core/widgets/message_bubble.dart';
import 'package:lestsschatee/features/chats/application/chat_list_controller.dart';
import 'package:lestsschatee/features/chats/presentation/chat_list_screen.dart';
import 'package:lestsschatee/features/chats/presentation/home_shell.dart';
import 'package:lestsschatee/features/contacts/application/contacts_controller.dart';
import 'package:lestsschatee/features/contacts/presentation/contacts_screen.dart';
import 'package:lestsschatee/features/conversation/application/conversation_controller.dart';
import 'package:lestsschatee/features/conversation/presentation/conversation_screen.dart';
import 'package:lestsschatee/features/profile/application/profile_controller.dart';
import 'package:lestsschatee/features/profile/presentation/edit_profile_screen.dart';
import 'package:lestsschatee/features/profile/presentation/profile_screen.dart';
import 'package:lestsschatee/features/settings/application/theme_mode_controller.dart';
import 'package:lestsschatee/features/settings/presentation/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---------------------------------------------------------------- fake data

const _me = Profile(
  id: 'me',
  name: 'Maya Lin',
  about: 'Tending a small balcony garden and reading slowly.',
);
const _liam = Profile(id: 'liam', name: 'Liam Sato', about: 'Available');
const _elena = Profile(
  id: 'elena',
  name: 'Elena Novak with a very long family name that keeps going',
);

final _now = DateTime.now();

List<ConversationSummary> _chats() => [
      ConversationSummary(
        conversationId: 'c1',
        lastMessageAt: _now,
        other: _liam,
        lastMessageContent: 'See you at the botanical garden at 4, bring tea',
        lastMessageSenderId: 'liam',
        unreadCount: 2,
      ),
      ConversationSummary(
        conversationId: 'c2',
        lastMessageAt: _now.subtract(const Duration(days: 1)),
        other: _elena,
        lastMessageContent: 'Sent over the notes from this morning',
        lastMessageSenderId: 'me',
        lastMessageCreatedAt: _now.subtract(const Duration(days: 1)),
        otherLastReadAt: _now,
        unreadCount: 0,
      ),
    ];

List<ChatMessage> _messages() => [
      ChatMessage(
        id: 'm1',
        conversationId: 'c1',
        senderId: 'liam',
        content: 'Hey Maya! Are you still heading to the conservatory this '
            'afternoon?',
        createdAt: _now.subtract(const Duration(days: 1, minutes: 9)),
      ),
      ChatMessage(
        id: 'm2',
        conversationId: 'c1',
        senderId: 'me',
        content: 'Yes, leaving in about twenty minutes.',
        createdAt: _now.subtract(const Duration(minutes: 8)),
      ),
      ChatMessage(
        id: 'm3',
        conversationId: 'c1',
        senderId: 'me',
        content: 'Supercalifragilisticexpialidocious' * 4,
        createdAt: _now.subtract(const Duration(minutes: 2)),
        status: MessageStatus.failed,
      ),
      ChatMessage(
        id: 'm4',
        conversationId: 'c1',
        senderId: 'me',
        content: 'On my way',
        createdAt: _now.subtract(const Duration(minutes: 1)),
        status: MessageStatus.sending,
      ),
    ];

// -------------------------------------------------------------------- fakes

class _FakeChatList extends ChatListController {
  _FakeChatList(this.rows);
  final List<ConversationSummary> rows;

  @override
  Future<List<ConversationSummary>> build() async => rows;
}

class _FailingChatList extends ChatListController {
  @override
  Future<List<ConversationSummary>> build() async =>
      throw Exception('SocketException: secret internal detail');
}

class _FakeConversation extends ConversationController {
  _FakeConversation(super.conversationId, this.fake);
  final ConversationState fake;

  @override
  Future<ConversationState> build() async => fake;

  @override
  void setTyping(bool isTyping) {}
}

class _FakeProfile extends MyProfileController {
  @override
  Future<Profile?> build() async => _me;
}

class _FakeOnline extends OnlineUsersController {
  @override
  Set<String> build() => const {'liam'};
}

// ------------------------------------------------------------------ harness

const _sizes = {
  'small phone': Size(320, 568),
  'large phone': Size(430, 932),
};

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  required Size size,
  required bool dark,
  List<ConversationSummary>? chats,
  ConversationState? conversation,
  ThemeMode? themeMode,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues(
    themeMode == null ? {} : {'theme_mode': themeMode.name},
  );
  final preferences = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        currentUserIdProvider.overrideWithValue('me'),
        currentUserEmailProvider.overrideWithValue('maya.lin@leafchat.app'),
        onlineUsersProvider.overrideWith(_FakeOnline.new),
        myProfileProvider.overrideWith(_FakeProfile.new),
        chatListProvider.overrideWith(() => _FakeChatList(chats ?? _chats())),
        contactsSearchProvider
            .overrideWith((ref, query) async => [_elena, _liam]),
        conversationProvider.overrideWith2(
          (id) => _FakeConversation(
            id,
            conversation ??
                ConversationState(
                  messages: _messages(),
                  hasMore: true,
                  other: _liam,
                  otherLastReadAt: _now.subtract(const Duration(minutes: 5)),
                  isOtherTyping: true,
                ),
          ),
        ),
      ],
      child: Consumer(
        builder: (context, ref, _) => MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: themeMode == null
              ? (dark ? ThemeMode.dark : ThemeMode.light)
              : ref.watch(themeModeProvider),
          home: screen,
        ),
      ),
    ),
  );
  // Let the fake futures complete and the cross-fade finish. The typing dots
  // animate forever, so pumpAndSettle cannot be used here.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(() => AppTheme.useSystemFont = true);

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    for (final dark in [false, true]) {
      final label = '$name, ${dark ? 'dark' : 'light'}';

      testWidgets('Chat list ($label)', (tester) async {
        await _pump(tester, const ChatListScreen(), size: size, dark: dark);
        expect(find.text('Chats'), findsOneWidget);
        expect(find.text('Liam Sato'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('Yesterday'), findsOneWidget);
        expect(find.bySemanticsLabel('Read'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Conversation ($label)', (tester) async {
        await _pump(
          tester,
          const ConversationScreen(conversationId: 'c1', initialOther: _liam),
          size: size,
          dark: dark,
        );
        expect(find.text('Online'), findsOneWidget);
        expect(find.text('Typing...'), findsOneWidget);
        // The list is lazy; on the small phone the day chip is off screen.
        if (size.height > 800) expect(find.text('Today'), findsOneWidget);
        expect(find.text('Not sent. Tap to retry'), findsOneWidget);
        expect(find.byType(MessageBubble), findsWidgets);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Contacts ($label)', (tester) async {
        await _pump(tester, const ContactsScreen(), size: size, dark: dark);
        expect(find.text('Contacts'), findsOneWidget);
        expect(find.text('Online'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Profile ($label)', (tester) async {
        await _pump(tester, const ProfileScreen(), size: size, dark: dark);
        expect(find.text('Maya Lin'), findsOneWidget);
        expect(find.text('maya.lin@leafchat.app'), findsOneWidget);
        expect(find.text('Edit profile'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Edit profile ($label)', (tester) async {
        await _pump(
          tester,
          const EditProfileScreen(),
          size: size,
          dark: dark,
        );
        expect(find.widgetWithText(TextFormField, 'Maya Lin'), findsOneWidget);
        expect(find.text('Save'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Settings with bottom navigation ($label)', (tester) async {
        await _pump(
          tester,
          Scaffold(
            body: const SettingsScreen(),
            bottomNavigationBar: HomeBottomNav(index: 2, onSelect: (_) {}),
          ),
          size: size,
          dark: dark,
        );
        expect(find.text('Dark mode'), findsOneWidget);
        expect(find.text('Log out'), findsOneWidget);
        expect(find.text('Contacts'), findsOneWidget);
        // The bar must hug its content, not cover the screen.
        expect(tester.getSize(find.byType(HomeBottomNav)).height, lessThan(90));
        expect(tester.takeException(), isNull);
      });
    }
  }

  const phone = Size(390, 844);

  testWidgets('Chat list shows an empty state', (tester) async {
    await _pump(
      tester,
      const ChatListScreen(),
      size: phone,
      dark: false,
      chats: const [],
    );
    expect(find.text('No conversations yet'), findsOneWidget);
  });

  testWidgets('Chat list search filters by name and message', (tester) async {
    await _pump(tester, const ChatListScreen(), size: phone, dark: false);
    await tester.enterText(find.byType(TextField), 'botanical');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Liam Sato'), findsOneWidget);
    expect(find.textContaining('Elena'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('No matches'), findsOneWidget);
  });

  testWidgets('errors are shown in friendly words, never raw exceptions',
      (tester) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          currentUserIdProvider.overrideWithValue('me'),
          onlineUsersProvider.overrideWith(_FakeOnline.new),
          myProfileProvider.overrideWith(_FakeProfile.new),
          chatListProvider.overrideWith(_FailingChatList.new),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const ChatListScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text("Couldn't load your chats"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.textContaining('SocketException'), findsNothing);
    expect(find.textContaining('secret internal detail'), findsNothing);
  });

  testWidgets('Conversation shows an empty state before the first message',
      (tester) async {
    await _pump(
      tester,
      const ConversationScreen(conversationId: 'c9'),
      size: phone,
      dark: false,
      conversation: const ConversationState(
        messages: [],
        hasMore: false,
        other: _liam,
      ),
    );
    expect(find.text('Say hello'), findsOneWidget);
    expect(find.text('Liam Sato'), findsOneWidget);
  });

  testWidgets('theme switches change the saved theme mode', (tester) async {
    await _pump(
      tester,
      const SettingsScreen(),
      size: phone,
      dark: false,
      themeMode: ThemeMode.light,
    );
    final preferences = await SharedPreferences.getInstance();
    BuildContext context() => tester.element(find.byType(SettingsScreen));
    Finder switchNamed(String label) => find.byWidgetPredicate(
          (widget) => widget is AppSwitch && widget.semanticLabel == label,
        );

    expect(Theme.of(context()).brightness, Brightness.light);

    await tester.tap(switchNamed('Dark mode'));
    await tester.pumpAndSettle();
    expect(preferences.getString('theme_mode'), 'dark');
    expect(Theme.of(context()).brightness, Brightness.dark);

    await tester.tap(switchNamed('Use device theme'));
    await tester.pumpAndSettle();
    expect(preferences.getString('theme_mode'), 'system');
  });
}
