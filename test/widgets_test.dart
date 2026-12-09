import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lestsschatee/core/models/chat_message.dart';
import 'package:lestsschatee/core/theme/app_theme.dart';
import 'package:lestsschatee/core/widgets/message_bubble.dart';
import 'package:lestsschatee/core/widgets/message_input_bar.dart';
import 'package:lestsschatee/core/widgets/primary_button.dart';
import 'package:lestsschatee/core/widgets/two_line_tile.dart';
import 'package:lestsschatee/features/auth/presentation/sign_in_screen.dart';
import 'package:lestsschatee/features/auth/presentation/sign_up_screen.dart';
import 'package:lestsschatee/features/auth/presentation/welcome_screen.dart';

/// Smallest and largest phone sizes the layouts are checked against.
const _phones = {'small phone': Size(320, 568), 'large phone': Size(430, 932)};

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(390, 844),
  bool dark = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: child,
      ),
    ),
  );
  await tester.pump();
}

ChatMessage _message({
  String content = 'See you at the garden at 4:00',
  MessageStatus status = MessageStatus.sent,
}) {
  return ChatMessage(
    id: 'm1',
    conversationId: 'c1',
    senderId: 'u1',
    content: content,
    createdAt: DateTime(2026, 12, 3, 16, 12),
    status: status,
  );
}

void main() {
  setUpAll(() => AppTheme.useSystemFont = true);

  group('themes', () {
    test('light and dark use the Figma palette', () {
      expect(
        AppTheme.light.extension<AppColors>()!.primary,
        const Color(0xFF3E9B6E),
      );
      expect(AppTheme.light.scaffoldBackgroundColor, const Color(0xFFFAFBF9));
      expect(
        AppTheme.dark.extension<AppColors>()!.primary,
        const Color(0xFF6FCF97),
      );
      expect(AppTheme.dark.scaffoldBackgroundColor, const Color(0xFF101412));
      expect(AppTheme.dark.brightness, Brightness.dark);
    });
  });

  group('MessageBubble', () {
    testWidgets('shows text, time and a read tick for my message', (
      tester,
    ) async {
      await _pump(
        tester,
        Scaffold(
          body: MessageBubble(message: _message(), isMine: true, isRead: true),
        ),
      );
      expect(find.text('See you at the garden at 4:00'), findsOneWidget);
      expect(find.text('4:12 PM'), findsOneWidget);
      expect(find.bySemanticsLabel('Read'), findsOneWidget);
    });

    testWidgets('a failed message offers a retry', (tester) async {
      var retried = false;
      await _pump(
        tester,
        Scaffold(
          body: MessageBubble(
            message: _message(status: MessageStatus.failed),
            isMine: true,
            isRead: false,
            onRetry: () => retried = true,
          ),
        ),
      );
      await tester.tap(find.text('Not sent. Tap to retry'));
      expect(retried, isTrue);
    });

    testWidgets('long text wraps without overflowing on a small phone', (
      tester,
    ) async {
      await _pump(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: MessageBubble(
              message: _message(content: 'word ' * 80),
              isMine: false,
              isRead: false,
            ),
          ),
        ),
        size: _phones['small phone']!,
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('TwoLineTile ellipsises long content and shows the badge', (
    tester,
  ) async {
    await _pump(
      tester,
      Scaffold(
        body: TwoLineTile(
          name: 'A very long contact name that will not fit on one line',
          subtitle: 'An equally long message preview that needs truncating',
          time: 'Yesterday',
          unreadCount: 120,
          isOnline: true,
          highlightTime: true,
          subtitleLeading: const ReadTick(isRead: false),
          onTap: () {},
        ),
      ),
      size: _phones['small phone']!,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('99+'), findsOneWidget);
  });

  testWidgets('PrimaryButton shows a spinner and ignores taps while loading', (
    tester,
  ) async {
    var taps = 0;
    await _pump(
      tester,
      Scaffold(
        body: PrimaryButton(
          label: 'Continue',
          isLoading: true,
          onPressed: () => taps++,
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(PrimaryButton));
    expect(taps, 0);
  });

  testWidgets('MessageInputBar only sends when there is text', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var sent = 0;
    await _pump(
      tester,
      Scaffold(
        body: Column(
          children: [
            const Spacer(),
            MessageInputBar(
              controller: controller,
              onSend: () => sent++,
              onAttach: () {},
            ),
          ],
        ),
      ),
      size: _phones['small phone']!,
    );

    await tester.tap(find.bySemanticsLabel('Send message'));
    expect(sent, 0);

    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send message'));
    expect(sent, 1);
    expect(tester.takeException(), isNull);
  });

  group('auth screens fit every phone size', () {
    for (final MapEntry(key: name, value: size) in _phones.entries) {
      for (final dark in [false, true]) {
        final label = '$name, ${dark ? 'dark' : 'light'}';

        testWidgets('Welcome ($label)', (tester) async {
          await _pump(tester, const WelcomeScreen(), size: size, dark: dark);
          expect(find.text('radiooooyeeee'), findsOneWidget);
          expect(find.text('Get started'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('Sign in ($label)', (tester) async {
          await _pump(tester, const SignInScreen(), size: size, dark: dark);
          expect(find.text('Continue'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('Sign up ($label)', (tester) async {
          await _pump(tester, const SignUpScreen(), size: size, dark: dark);
          expect(find.text('Name'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  testWidgets('Sign in validates the form before calling the server', (
    tester,
  ) async {
    await _pump(tester, const SignInScreen());

    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Enter your email.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'not-an-email');
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
  });
}
