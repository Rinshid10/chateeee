import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lestsschatee/core/models/chat_message.dart';
import 'package:lestsschatee/core/theme/app_theme.dart';
import 'package:lestsschatee/core/utils/formatters.dart';
import 'package:lestsschatee/core/widgets/message_bubble.dart';
import 'package:lestsschatee/core/widgets/message_input_bar.dart';
import 'package:lestsschatee/features/conversation/application/voice_playback_controller.dart';
import 'package:lestsschatee/features/conversation/presentation/voice_message.dart';

class _FakePlayer implements VoicePlayer {
  final positions = StreamController<Duration>.broadcast();
  final completions = StreamController<void>.broadcast();
  final calls = <String>[];

  @override
  Stream<Duration> get position => positions.stream;

  @override
  Stream<void> get completed => completions.stream;

  @override
  Future<void> play(String url) async => calls.add('play $url');

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> resume() async => calls.add('resume');

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<void> dispose() async {
    await positions.close();
    await completions.close();
  }
}

void main() {
  setUpAll(() => AppTheme.useSystemFont = true);

  test('voice messages are told apart from photos by file type', () {
    final path = 'chat/${voiceFileId('abc', const Duration(seconds: 7))}.webm';
    expect(path, 'chat/abc-7000ms.webm');
    expect(isVoiceAttachment(path), isTrue);
    expect(isVoiceAttachment('chat/abc.m4a'), isTrue);
    expect(isVoiceAttachment('chat/abc.jpg'), isFalse);
    expect(isVoiceAttachment(null), isFalse);
    expect(voiceLengthFromPath(path), const Duration(seconds: 7));
    expect(voiceLengthFromPath('chat/abc.m4a'), isNull);
    expect(formatClock(const Duration(seconds: 7)), '0:07');
    expect(formatClock(const Duration(seconds: 135)), '2:15');
  });

  testWidgets('the input bar records, then sends or discards', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = TextEditingController();
    addTearDown(controller.dispose);
    DateTime? since;
    final events = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                const Spacer(),
                MessageInputBar(
                  controller: controller,
                  onSend: () => events.add('text'),
                  onAttach: () {},
                  recordingSince: since,
                  onRecordStart: () => setState(() => since = DateTime.now()),
                  onRecordCancel: () => setState(() {
                    since = null;
                    events.add('discard');
                  }),
                  onRecordSend: () => setState(() {
                    since = null;
                    events.add('voice');
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Empty field: microphone. With text: send.
    expect(find.bySemanticsLabel('Record a voice message'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Hi');
    await tester.pump();
    expect(find.bySemanticsLabel('Record a voice message'), findsNothing);
    expect(find.bySemanticsLabel('Send message'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();

    await tester.tap(find.bySemanticsLabel('Record a voice message'));
    await tester.pump();
    expect(find.text('Recording…'), findsOneWidget);
    expect(find.text('0:00'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Discard recording'));
    await tester.pump();
    expect(events, ['discard']);
    expect(find.byType(TextField), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Record a voice message'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send voice message'));
    await tester.pump();
    expect(events, ['discard', 'voice']);
  });

  for (final size in const [Size(320, 568), Size(430, 932)]) {
    for (final isMine in [true, false]) {
      testWidgets('a voice bubble plays and pauses ($size, mine: $isMine)', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const path = 'c/abc-10000ms.m4a';
        final player = _FakePlayer();
        final container = ProviderContainer(
          overrides: [voicePlayerProvider.overrideWithValue(player)],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: isMine ? AppTheme.light : AppTheme.dark,
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: MessageBubble(
                    message: ChatMessage(
                      id: 'abc',
                      conversationId: 'c',
                      senderId: 'me',
                      content: '',
                      attachmentUrl: path,
                      createdAt: DateTime(2026, 1, 1, 9, 30),
                    ),
                    isMine: isMine,
                    isRead: false,
                    attachment: VoiceMessage(path: path, isMine: isMine),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('0:10'), findsOneWidget);

        // Drive playback directly so no storage link is needed.
        final playback = container.read(voicePlaybackProvider.notifier);
        await tester.runAsync(
          () => playback.toggle(path, () async => 'https://example.test/a'),
        );
        await tester.pump();
        expect(player.calls, ['play https://example.test/a']);
        expect(find.bySemanticsLabel('Pause voice message'), findsOneWidget);

        player.positions.add(const Duration(seconds: 4));
        await tester.pump();
        await tester.pump();
        expect(find.text('0:04'), findsOneWidget);
        expect(
          tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value,
          closeTo(0.4, 0.001),
        );

        await tester.runAsync(() => playback.toggle(path, () async => ''));
        await tester.pump();
        expect(player.calls.last, 'pause');
        expect(find.bySemanticsLabel('Play voice message'), findsOneWidget);

        player.completions.add(null);
        await tester.pump();
        await tester.pump();
        expect(find.text('0:10'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
