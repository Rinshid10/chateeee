import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Thrown when the microphone cannot be opened for a call.
class CallMicrophoneUnavailable implements Exception {
  const CallMicrophoneUnavailable();
}

/// The audio side of one call: microphone, the link to the other person and
/// their sound.
abstract class CallMedia {
  /// Opens the microphone and prepares the link. [onIce] gets network
  /// details to pass to the other person; [onConnected] reports the link
  /// coming up (true) or failing (false).
  Future<void> open({
    required void Function(Map<String, dynamic> candidate) onIce,
    required void Function(bool connected) onConnected,
  });

  Future<Map<String, dynamic>> createOffer();
  Future<Map<String, dynamic>> createAnswer(Map<String, dynamic> offer);
  Future<void> acceptAnswer(Map<String, dynamic> answer);
  Future<void> addIce(Map<String, dynamic> candidate);
  void setMuted(bool muted);
  Future<void> setSpeaker(bool on);
  Future<void> close();
}

final callMediaProvider = Provider<CallMedia>((ref) {
  final media = WebRtcCallMedia();
  ref.onDispose(media.close);
  return media;
});

class WebRtcCallMedia implements CallMedia {
  RTCPeerConnection? _connection;
  MediaStream? _microphone;
  RTCVideoRenderer? _speaker;
  bool _remoteSet = false;
  final _pendingIce = <RTCIceCandidate>[];

  // Public STUN servers only help the two devices find each other; the audio
  // itself goes directly between them.
  static const _config = {
    'iceServers': [
      {
        'urls': [
          'stun:stun.l.google.com:19302',
          'stun:stun1.l.google.com:19302',
        ],
      },
    ],
  };

  @override
  Future<void> open({
    required void Function(Map<String, dynamic> candidate) onIce,
    required void Function(bool connected) onConnected,
  }) async {
    await close();

    final MediaStream microphone;
    try {
      microphone = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': false,
      });
    } catch (_) {
      throw const CallMicrophoneUnavailable();
    }
    _microphone = microphone;

    final connection = await createPeerConnection(_config);
    _connection = connection;
    for (final track in microphone.getAudioTracks()) {
      await connection.addTrack(track, microphone);
    }

    connection.onIceCandidate = (candidate) {
      if (candidate.candidate == null) return;
      onIce(Map<String, dynamic>.from(candidate.toMap() as Map));
    };
    connection.onIceConnectionState = (state) {
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        onConnected(true);
      } else if (state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
        onConnected(false);
      }
    };
    connection.onTrack = (event) async {
      // Phones play the other person's audio on their own; a browser needs
      // it attached to an (invisible) media element.
      if (!kIsWeb || event.streams.isEmpty) return;
      final speaker = _speaker ??= RTCVideoRenderer();
      await speaker.initialize();
      speaker.srcObject = event.streams.first;
    };
  }

  @override
  Future<Map<String, dynamic>> createOffer() async {
    final connection = _connection!;
    final offer = await connection.createOffer({'offerToReceiveAudio': true});
    await connection.setLocalDescription(offer);
    return Map<String, dynamic>.from(offer.toMap() as Map);
  }

  @override
  Future<Map<String, dynamic>> createAnswer(Map<String, dynamic> offer) async {
    final connection = _connection!;
    await _setRemote(offer);
    final answer = await connection.createAnswer();
    await connection.setLocalDescription(answer);
    return Map<String, dynamic>.from(answer.toMap() as Map);
  }

  @override
  Future<void> acceptAnswer(Map<String, dynamic> answer) => _setRemote(answer);

  Future<void> _setRemote(Map<String, dynamic> description) async {
    final connection = _connection;
    if (connection == null) return;
    await connection.setRemoteDescription(
      RTCSessionDescription(
        description['sdp'] as String?,
        description['type'] as String?,
      ),
    );
    _remoteSet = true;
    for (final candidate in _pendingIce) {
      await connection.addCandidate(candidate);
    }
    _pendingIce.clear();
  }

  @override
  Future<void> addIce(Map<String, dynamic> candidate) async {
    final connection = _connection;
    if (connection == null) return;
    final parsed = RTCIceCandidate(
      candidate['candidate'] as String?,
      candidate['sdpMid'] as String?,
      (candidate['sdpMLineIndex'] as num?)?.toInt(),
    );
    // Network details can arrive before the offer/answer; keep them until
    // the connection is ready for them.
    if (_remoteSet) {
      await connection.addCandidate(parsed);
    } else {
      _pendingIce.add(parsed);
    }
  }

  @override
  void setMuted(bool muted) {
    for (final track in _microphone?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      track.enabled = !muted;
    }
  }

  @override
  Future<void> setSpeaker(bool on) async {
    if (kIsWeb) return;
    await Helper.setSpeakerphoneOn(on);
  }

  @override
  Future<void> close() async {
    final connection = _connection;
    final microphone = _microphone;
    final speaker = _speaker;
    _connection = null;
    _microphone = null;
    _speaker = null;
    _remoteSet = false;
    _pendingIce.clear();

    try {
      speaker?.srcObject = null;
      await speaker?.dispose();
      for (final track in microphone?.getTracks() ?? <MediaStreamTrack>[]) {
        await track.stop();
      }
      await microphone?.dispose();
      await connection?.close();
    } catch (_) {
      // Already gone.
    }
  }
}
