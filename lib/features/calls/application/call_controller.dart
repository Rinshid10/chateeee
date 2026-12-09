import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/models/profile.dart';
import '../../../core/supabase/supabase_providers.dart';
import '../../profile/application/profile_controller.dart';
import '../data/call_media.dart';
import '../data/call_signaling.dart';

enum CallPhase {
  /// No call.
  idle,

  /// We are calling and it is ringing on the other side.
  outgoing,

  /// Someone is calling us.
  incoming,

  /// Answered; the audio link is being set up.
  connecting,

  /// Talking.
  active,

  /// Just finished; [CallState.message] says why.
  ended,
}

@immutable
class CallState {
  const CallState({
    this.phase = CallPhase.idle,
    this.peer,
    this.video = false,
    this.muted = false,
    this.speaker = false,
    this.cameraOn = true,
    this.frontCamera = true,
    this.mediaReady = false,
    this.connectedAt,
    this.message,
  });

  final CallPhase phase;

  /// The other person.
  final Profile? peer;

  /// A video call rather than a voice call.
  final bool video;
  final bool muted;
  final bool speaker;

  /// Whether we are sending our picture (video calls).
  final bool cameraOn;
  final bool frontCamera;

  /// The camera and microphone are open, so our own picture can be shown.
  final bool mediaReady;
  final DateTime? connectedAt;
  final String? message;

  CallState copyWith({
    CallPhase? phase,
    bool? muted,
    bool? speaker,
    bool? cameraOn,
    bool? frontCamera,
    bool? mediaReady,
    DateTime? connectedAt,
  }) {
    return CallState(
      phase: phase ?? this.phase,
      peer: peer,
      video: video,
      muted: muted ?? this.muted,
      speaker: speaker ?? this.speaker,
      cameraOn: cameraOn ?? this.cameraOn,
      frontCamera: frontCamera ?? this.frontCamera,
      mediaReady: mediaReady ?? this.mediaReady,
      connectedAt: connectedAt ?? this.connectedAt,
      message: message,
    );
  }
}

final callProvider = NotifierProvider<CallController, CallState>(
  CallController.new,
);

/// One-to-one voice calls for the signed-in user: listens for incoming
/// calls, places outgoing ones and runs the call from ringing to hang-up.
class CallController extends Notifier<CallState> {
  static const ringTimeout = Duration(seconds: 40);
  static const endedNotice = Duration(seconds: 2);
  static const _uuid = Uuid();

  late CallSignaling _signaling;
  late CallMedia _media;
  String? _userId;
  String? _callId;
  bool _isCaller = false;
  Timer? _ringTimer;
  Timer? _endedTimer;

  @override
  CallState build() {
    final signaling = ref.watch(callSignalingProvider);
    final media = ref.watch(callMediaProvider);
    final userId = ref.watch(currentUserIdProvider);
    _signaling = signaling;
    _media = media;
    _userId = userId;
    _callId = null;

    if (userId != null) signaling.listenInbox(userId, _onSignal);
    ref.onDispose(() {
      _ringTimer?.cancel();
      _endedTimer?.cancel();
      unawaited(media.close().catchError((Object _) {}));
      unawaited(signaling.leavePeer().catchError((Object _) {}));
      unawaited(signaling.stopInbox().catchError((Object _) {}));
    });
    return const CallState();
  }

  bool get _busy =>
      state.phase != CallPhase.idle && state.phase != CallPhase.ended;

  // ----------------------------------------------------------------- actions

  /// Calls [peer], with the camera on for a [video] call.
  Future<void> start(Profile peer, {bool video = false}) async {
    final userId = _userId;
    if (userId == null || _busy) return;

    final callId = _uuid.v4();
    _begin(callId, isCaller: true);
    state = CallState(
      phase: CallPhase.outgoing,
      peer: peer,
      video: video,
      speaker: video,
    );

    try {
      await _openMedia(callId, video: video);
      if (_callId != callId) return;
      await _signaling.joinPeer(peer.id, _onSignal);
      if (_callId != callId) return;

      final me = ref.read(myProfileProvider).value;
      await _send(CallSignalType.invite, {
        'to': peer.id,
        'name': me?.displayName ?? '',
        'avatar_url': me?.avatarUrl,
        'video': video,
      });
      _ringTimer = Timer(ringTimeout, () {
        unawaited(_send(CallSignalType.end, {'reason': 'cancelled'}));
        unawaited(_finish('No answer'));
      });
    } on CallMicrophoneUnavailable {
      if (_callId == callId) {
        await _finish('Allow microphone access to make calls.');
      }
    } on CallCameraUnavailable {
      if (_callId == callId) {
        await _finish('Allow camera and microphone access for video calls.');
      }
    } catch (_) {
      if (_callId == callId) await _finish("Couldn't start the call.");
    }
  }

  /// Answers the incoming call.
  Future<void> accept() async {
    final callId = _callId;
    if (callId == null || state.phase != CallPhase.incoming) return;
    _ringTimer?.cancel();
    state = state.copyWith(phase: CallPhase.connecting);

    try {
      await _openMedia(callId, video: state.video);
      if (_callId != callId) return;
      await _send(CallSignalType.accept);
    } on CallMicrophoneUnavailable {
      if (_callId != callId) return;
      await _send(CallSignalType.end, {'reason': 'declined'});
      await _finish('Allow microphone access to answer calls.');
    } on CallCameraUnavailable {
      if (_callId != callId) return;
      await _send(CallSignalType.end, {'reason': 'declined'});
      await _finish('Allow camera and microphone access for video calls.');
    } catch (_) {
      if (_callId != callId) return;
      await _send(CallSignalType.end, {'reason': 'declined'});
      await _finish("Couldn't answer the call.");
    }
  }

  /// Declines, cancels or hangs up, depending on where the call is.
  Future<void> hangUp() async {
    if (!_busy) return;
    final reason = switch (state.phase) {
      CallPhase.incoming => 'declined',
      CallPhase.outgoing => 'cancelled',
      _ => 'ended',
    };
    await _send(CallSignalType.end, {'reason': reason});
    await _finish('Call ended');
  }

  void toggleMute() {
    if (!_busy) return;
    final muted = !state.muted;
    _media.setMuted(muted);
    state = state.copyWith(muted: muted);
  }

  /// Stops or resumes sending our picture.
  void toggleCamera() {
    if (!_busy || !state.video) return;
    final on = !state.cameraOn;
    _media.setCameraOn(on);
    state = state.copyWith(cameraOn: on);
  }

  /// Swaps between the front and back camera.
  Future<void> switchCamera() async {
    if (!_busy || !state.video) return;
    try {
      await _media.switchCamera();
      if (ref.mounted && _busy) {
        state = state.copyWith(frontCamera: !state.frontCamera);
      }
    } catch (_) {
      // Only one camera; nothing to switch to.
    }
  }

  Future<void> toggleSpeaker() async {
    if (!_busy) return;
    final speaker = !state.speaker;
    state = state.copyWith(speaker: speaker);
    try {
      await _media.setSpeaker(speaker);
    } catch (_) {
      // Not available on this device; the switch simply has no effect.
    }
  }

  // ----------------------------------------------------------------- signals

  void _onSignal(CallSignal signal) {
    if (!ref.mounted || signal.from == _userId) return;

    if (signal.type == CallSignalType.invite) {
      _onInvite(signal);
      return;
    }
    // Other people's calls can share an inbox; only ours matter.
    if (signal.callId != _callId) return;

    switch (signal.type) {
      case CallSignalType.invite:
        break;
      case CallSignalType.accept:
        if (!_isCaller || state.phase != CallPhase.outgoing) return;
        _ringTimer?.cancel();
        state = state.copyWith(phase: CallPhase.connecting);
        _guard(() async {
          final offer = await _media.createOffer();
          await _send(CallSignalType.offer, offer);
        });
      case CallSignalType.offer:
        if (_isCaller || state.phase != CallPhase.connecting) return;
        _guard(() async {
          final answer = await _media.createAnswer(signal.data);
          await _send(CallSignalType.answer, answer);
        });
      case CallSignalType.answer:
        if (!_isCaller) return;
        _guard(() => _media.acceptAnswer(signal.data));
      case CallSignalType.ice:
        _guard(() => _media.addIce(signal.data));
      case CallSignalType.end:
        final name = state.peer?.displayName ?? 'They';
        final wasRinging = state.phase == CallPhase.incoming;
        unawaited(
          _finish(switch (signal.data['reason']) {
            'declined' => 'Call declined',
            'busy' => '$name is on another call',
            _ => wasRinging ? 'Missed call' : 'Call ended',
          }),
        );
    }
  }

  void _onInvite(CallSignal signal) {
    final userId = _userId;
    // When we are calling someone we also hear invites meant for them.
    if (userId == null || signal.data['to'] != userId) return;

    if (_busy) {
      if (signal.callId == _callId) return;
      unawaited(
        _signaling
            .send(
              CallSignal(
                type: CallSignalType.end,
                callId: signal.callId,
                from: userId,
                data: const {'reason': 'busy'},
              ),
              onInbox: true,
            )
            .catchError((Object _) {}),
      );
      return;
    }

    final video = signal.data['video'] == true;
    _begin(signal.callId, isCaller: false);
    state = CallState(
      phase: CallPhase.incoming,
      video: video,
      speaker: video,
      peer: Profile(
        id: signal.from,
        name: (signal.data['name'] as String?) ?? '',
        avatarUrl: signal.data['avatar_url'] as String?,
      ),
    );
    _ringTimer = Timer(ringTimeout, () => unawaited(_finish('Missed call')));
  }

  // ------------------------------------------------------------------- utils

  void _begin(String callId, {required bool isCaller}) {
    _ringTimer?.cancel();
    _endedTimer?.cancel();
    _callId = callId;
    _isCaller = isCaller;
  }

  Future<void> _openMedia(String callId, {required bool video}) async {
    await _media.open(
      video: video,
      onIce: (candidate) {
        if (_callId == callId) unawaited(_send(CallSignalType.ice, candidate));
      },
      onConnected: (connected) {
        if (!ref.mounted || _callId != callId) return;
        if (!connected) {
          unawaited(_send(CallSignalType.end, {'reason': 'ended'}));
          unawaited(_finish('Connection lost'));
        } else if (state.phase == CallPhase.connecting) {
          state = state.copyWith(
            phase: CallPhase.active,
            connectedAt: DateTime.now(),
          );
        }
      },
    );
    if (ref.mounted && _callId == callId) {
      state = state.copyWith(mediaReady: true);
    }
  }

  /// Sends a message about the current call. Never throws.
  Future<void> _send(
    CallSignalType type, [
    Map<String, dynamic> data = const {},
  ]) async {
    final callId = _callId;
    final userId = _userId;
    if (callId == null || userId == null) return;
    try {
      await _signaling.send(
        CallSignal(type: type, callId: callId, from: userId, data: data),
        onInbox: !_isCaller,
      );
    } catch (_) {
      // The other side times out if this was important.
    }
  }

  /// Runs a set-up step; if it fails the call is ended on both sides.
  void _guard(Future<void> Function() step) {
    final callId = _callId;
    unawaited(
      step().catchError((Object _) async {
        if (!ref.mounted || _callId != callId) return;
        await _send(CallSignalType.end, {'reason': 'ended'});
        await _finish("Couldn't connect the call.");
      }),
    );
  }

  /// Tears the call down and shows [message] briefly before going idle.
  Future<void> _finish(String message) async {
    if (_callId == null) return;
    _callId = null;
    _ringTimer?.cancel();
    state = CallState(
      phase: CallPhase.ended,
      peer: state.peer,
      message: message,
    );
    _endedTimer?.cancel();
    _endedTimer = Timer(endedNotice, () {
      if (ref.mounted && state.phase == CallPhase.ended) {
        state = const CallState();
      }
    });

    try {
      await _media.close();
      await _signaling.leavePeer();
    } catch (_) {
      // Nothing left to clean up.
    }
  }
}
