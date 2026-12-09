import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lestsschatee/core/models/profile.dart';
import 'package:lestsschatee/core/supabase/supabase_providers.dart';
import 'package:lestsschatee/core/theme/app_theme.dart';
import 'package:lestsschatee/features/calls/application/call_controller.dart';
import 'package:lestsschatee/features/calls/data/call_media.dart';
import 'package:lestsschatee/features/calls/data/call_signaling.dart';
import 'package:lestsschatee/features/calls/presentation/call_gate.dart';
import 'package:lestsschatee/features/profile/application/profile_controller.dart';

/// Connects the fake signalling of two "phones" the way Realtime would.
class _Network {
  final inboxes = <String, List<void Function(CallSignal)>>{};

  void deliver(String inbox, CallSignal signal, Object sender) {
    for (final listener in [...?inboxes[inbox]]) {
      Future.microtask(() => listener(signal));
    }
  }
}

class _FakeSignaling implements CallSignaling {
  _FakeSignaling(this.network);

  final _Network network;
  final sent = <CallSignal>[];
  String? _inbox;
  String? _peer;
  void Function(CallSignal)? _inboxListener;
  void Function(CallSignal)? _peerListener;

  @override
  void listenInbox(String userId, void Function(CallSignal signal) onSignal) {
    _inbox = userId;
    _inboxListener = onSignal;
    network.inboxes.putIfAbsent(userId, () => []).add(onSignal);
  }

  @override
  Future<void> stopInbox() async {
    network.inboxes[_inbox]?.remove(_inboxListener);
  }

  @override
  Future<void> joinPeer(
    String peerId,
    void Function(CallSignal signal) onSignal,
  ) async {
    _peer = peerId;
    _peerListener = onSignal;
    network.inboxes.putIfAbsent(peerId, () => []).add(onSignal);
  }

  @override
  Future<void> leavePeer() async {
    network.inboxes[_peer]?.remove(_peerListener);
    _peer = null;
  }

  @override
  Future<void> send(CallSignal signal, {required bool onInbox}) async {
    sent.add(signal);
    final inbox = onInbox ? _inbox : _peer;
    if (inbox == null) return;
    // Like Realtime, the sender does not hear its own message.
    final own = onInbox ? _inboxListener : _peerListener;
    for (final listener in [...?network.inboxes[inbox]]) {
      if (listener != own) Future.microtask(() => listener(signal));
    }
  }
}

class _FakeMedia implements CallMedia {
  _FakeMedia({this.microphone = true});

  final bool microphone;
  bool? video;
  final log = <String>[];
  void Function(bool)? onConnected;

  @override
  Future<void> open({
    required bool video,
    required void Function(Map<String, dynamic> candidate) onIce,
    required void Function(bool connected) onConnected,
  }) async {
    if (!microphone) {
      if (video) throw const CallCameraUnavailable();
      throw const CallMicrophoneUnavailable();
    }
    this.video = video;
    this.onConnected = onConnected;
    log.add('open');
  }

  @override
  Widget localView() => const SizedBox.expand(key: Key('local-video'));

  @override
  Widget remoteView() => const SizedBox.expand(key: Key('remote-video'));

  @override
  void setCameraOn(bool on) => log.add('camera $on');

  @override
  Future<void> switchCamera() async => log.add('switch camera');

  @override
  Future<Map<String, dynamic>> createOffer() async {
    log.add('offer');
    return {'type': 'offer', 'sdp': 'o'};
  }

  @override
  Future<Map<String, dynamic>> createAnswer(Map<String, dynamic> offer) async {
    log.add('answer to ${offer['sdp']}');
    return {'type': 'answer', 'sdp': 'a'};
  }

  @override
  Future<void> acceptAnswer(Map<String, dynamic> answer) async {
    log.add('accepted ${answer['sdp']}');
    onConnected?.call(true);
  }

  @override
  Future<void> addIce(Map<String, dynamic> candidate) async {}

  @override
  void setMuted(bool muted) => log.add('muted $muted');

  @override
  Future<void> setSpeaker(bool on) async => log.add('speaker $on');

  @override
  Future<void> close() async => log.add('close');
}

class _NoProfile extends MyProfileController {
  @override
  Future<Profile?> build() async => const Profile(id: 'x', name: 'Maya');
}

class _Phone {
  _Phone(String userId, _Network network, {bool microphone = true})
    : media = _FakeMedia(microphone: microphone),
      signaling = _FakeSignaling(network) {
    container = ProviderContainer(
      overrides: [
        currentUserIdProvider.overrideWithValue(userId),
        callSignalingProvider.overrideWithValue(signaling),
        callMediaProvider.overrideWithValue(media),
        myProfileProvider.overrideWith(_NoProfile.new),
      ],
    );
    container.listen(callProvider, (_, _) {});
  }

  final _FakeMedia media;
  final _FakeSignaling signaling;
  late final ProviderContainer container;

  CallState get call => container.read(callProvider);
  CallController get controller => container.read(callProvider.notifier);
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('reads a signal from a Realtime broadcast as it arrives', () {
    const sent = CallSignal(
      type: CallSignalType.invite,
      callId: 'c1',
      from: 'u1',
      data: {'to': 'u2'},
    );
    // What the Supabase client does to a payload when sending it.
    final wire = sent.toPayload()
      ..['type'] = 'broadcast'
      ..['event'] = 'call';
    final signal = CallSignal.fromBroadcast(wire);
    expect(
      CallSignal.fromBroadcast({
        'event': 'call',
        'type': 'broadcast',
        'payload': sent.toPayload(),
      })?.type,
      CallSignalType.invite,
    );
    expect(signal?.type, CallSignalType.invite);
    expect(signal?.callId, 'c1');
    expect(signal?.from, 'u1');
    expect(signal?.data['to'], 'u2');
    expect(CallSignal.fromBroadcast(const {'type': 'broadcast'}), isNull);
  });

  setUpAll(() => AppTheme.useSystemFont = true);

  const liam = Profile(id: 'liam', name: 'Liam');

  test('a call rings, is answered, connects and is hung up', () async {
    final network = _Network();
    final maya = _Phone('maya', network);
    final liamPhone = _Phone('liam', network);
    addTearDown(maya.container.dispose);
    addTearDown(liamPhone.container.dispose);
    await maya.container.read(myProfileProvider.future);

    await maya.controller.start(liam);
    await _settle();
    expect(maya.call.phase, CallPhase.outgoing);
    expect(liamPhone.call.phase, CallPhase.incoming);
    expect(liamPhone.call.peer?.displayName, 'Maya');

    await liamPhone.controller.accept();
    await _settle();
    expect(maya.media.log, ['open', 'offer', 'accepted a']);
    expect(liamPhone.media.log, ['open', 'answer to o']);
    expect(maya.call.phase, CallPhase.active);

    liamPhone.media.onConnected!(true);
    expect(liamPhone.call.phase, CallPhase.active);

    maya.controller.toggleMute();
    expect(maya.call.muted, isTrue);
    expect(maya.media.log.last, 'muted true');

    await liamPhone.controller.hangUp();
    await _settle();
    expect(liamPhone.call.phase, CallPhase.ended);
    expect(maya.call.phase, CallPhase.ended);
    expect(maya.call.message, 'Call ended');
    expect(maya.media.log.last, 'close');

    await Future<void>.delayed(
      CallController.endedNotice + const Duration(milliseconds: 100),
    );
    expect(maya.call.phase, CallPhase.idle);
    expect(liamPhone.call.phase, CallPhase.idle);
  });

  test('declining tells the caller', () async {
    final network = _Network();
    final maya = _Phone('maya', network);
    final liamPhone = _Phone('liam', network);
    addTearDown(maya.container.dispose);
    addTearDown(liamPhone.container.dispose);

    await maya.controller.start(liam);
    await _settle();
    await liamPhone.controller.hangUp();
    await _settle();
    expect(maya.call.message, 'Call declined');
    expect(liamPhone.call.phase, CallPhase.ended);
  });

  test('someone already on a call is reported as busy', () async {
    final network = _Network();
    final maya = _Phone('maya', network);
    final liamPhone = _Phone('liam', network);
    final noor = _Phone('noor', network);
    addTearDown(maya.container.dispose);
    addTearDown(liamPhone.container.dispose);
    addTearDown(noor.container.dispose);

    await maya.controller.start(liam);
    await _settle();
    await noor.controller.start(liam);
    await _settle();

    expect(noor.call.phase, CallPhase.ended);
    expect(noor.call.message, 'Liam is on another call');
    // The first call is not disturbed.
    expect(maya.call.phase, CallPhase.outgoing);
    expect(liamPhone.call.phase, CallPhase.incoming);
    expect(liamPhone.call.peer?.id, 'maya');
  });

  test('without a microphone the call ends with an explanation', () async {
    final network = _Network();
    final maya = _Phone('maya', network, microphone: false);
    addTearDown(maya.container.dispose);

    await maya.controller.start(liam);
    expect(maya.call.phase, CallPhase.ended);
    expect(maya.call.message, contains('microphone'));
    expect(maya.signaling.sent, isEmpty);
  });

  test('a video call opens the camera on both phones', () async {
    final network = _Network();
    final maya = _Phone('maya', network);
    final liamPhone = _Phone('liam', network);
    addTearDown(maya.container.dispose);
    addTearDown(liamPhone.container.dispose);

    await maya.controller.start(liam, video: true);
    await _settle();
    expect(maya.call.video, isTrue);
    expect(maya.media.video, isTrue);
    expect(liamPhone.call.phase, CallPhase.incoming);
    expect(liamPhone.call.video, isTrue);

    await liamPhone.controller.accept();
    await _settle();
    expect(liamPhone.media.video, isTrue);
    expect(maya.call.phase, CallPhase.active);

    maya.controller.toggleCamera();
    expect(maya.call.cameraOn, isFalse);
    expect(maya.media.log.last, 'camera false');
    await maya.controller.switchCamera();
    expect(maya.call.frontCamera, isFalse);
    expect(maya.media.log.last, 'switch camera');
  });

  test('camera buttons do nothing on a voice call', () async {
    final network = _Network();
    final maya = _Phone('maya', network);
    addTearDown(maya.container.dispose);

    await maya.controller.start(liam);
    expect(maya.media.video, isFalse);
    maya.controller.toggleCamera();
    await maya.controller.switchCamera();
    expect(maya.call.cameraOn, isTrue);
    expect(maya.media.log, ['open']);
  });

  test('without a camera a video call ends with an explanation', () async {
    final network = _Network();
    final maya = _Phone('maya', network, microphone: false);
    addTearDown(maya.container.dispose);

    await maya.controller.start(liam, video: true);
    expect(maya.call.phase, CallPhase.ended);
    expect(maya.call.message, contains('camera'));
    expect(maya.signaling.sent, isEmpty);
  });

  for (final size in const [Size(320, 568), Size(430, 932)]) {
    testWidgets('video call screens fit ($size)', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final network = _Network();
      final maya = _Phone('maya', network);
      final liamPhone = _Phone('liam', network);
      addTearDown(maya.container.dispose);
      addTearDown(liamPhone.container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: liamPhone.container,
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => CallGate(child: child!),
            home: const Scaffold(body: Text('Chats')),
          ),
        ),
      );

      await tester.runAsync(() async {
        await maya.controller.start(liam, video: true);
        await _settle();
      });
      await tester.pump();
      expect(find.text('Incoming video call'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Answer'));
      await tester.runAsync(_settle);
      await tester.pump();
      // Our own picture fills the screen until the link is up.
      expect(find.byKey(const Key('local-video')), findsOneWidget);
      expect(find.byKey(const Key('remote-video')), findsNothing);

      liamPhone.media.onConnected!(true);
      await tester.pump();
      expect(find.byKey(const Key('remote-video')), findsOneWidget);
      expect(find.byKey(const Key('local-video')), findsOneWidget);
      expect(find.bySemanticsLabel('Flip'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.bySemanticsLabel('Camera off'));
      await tester.pump();
      expect(find.byKey(const Key('local-video')), findsNothing);
      expect(find.bySemanticsLabel('Camera on'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.bySemanticsLabel('End call'));
      await tester.runAsync(_settle);
      await tester.pump();
      expect(find.text('Call ended'), findsOneWidget);
      await tester.pump(CallController.endedNotice);
      await tester.pump();
      expect(find.byType(CallScreen), findsNothing);
    });
  }

  for (final size in const [Size(320, 568), Size(430, 932)]) {
    for (final dark in [false, true]) {
      testWidgets('call screens fit ($size, dark: $dark)', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final network = _Network();
        final maya = _Phone('maya', network);
        final liamPhone = _Phone('liam', network);
        addTearDown(maya.container.dispose);
        addTearDown(liamPhone.container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: liamPhone.container,
            child: MaterialApp(
              theme: dark ? AppTheme.dark : AppTheme.light,
              builder: (context, child) => CallGate(child: child!),
              home: const Scaffold(body: Text('Chats')),
            ),
          ),
        );
        expect(find.byType(CallScreen), findsNothing);

        await tester.runAsync(() async {
          await maya.controller.start(
            const Profile(
              id: 'liam',
              name: 'Liam With A Very Long Name That Should Not Overflow',
            ),
          );
          await _settle();
        });
        await tester.pump();
        expect(find.text('Incoming voice call'), findsOneWidget);
        expect(find.bySemanticsLabel('Answer'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.bySemanticsLabel('Answer'));
        await tester.runAsync(_settle);
        liamPhone.media.onConnected!(true);
        await tester.pump();
        expect(find.text('0:00'), findsOneWidget);
        expect(find.bySemanticsLabel('Mute'), findsOneWidget);
        expect(find.bySemanticsLabel('Speaker'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.bySemanticsLabel('End call'));
        await tester.runAsync(_settle);
        await tester.pump();
        expect(find.text('Call ended'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pump(CallController.endedNotice);
        await tester.pump();
        expect(find.byType(CallScreen), findsNothing);
        expect(find.text('Chats'), findsOneWidget);
      });
    }
  }
}
