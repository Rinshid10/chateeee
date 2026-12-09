import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Plays one audio link at a time.
abstract class VoicePlayer {
  Stream<Duration> get position;
  Stream<void> get completed;
  Future<void> play(String url);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();
}

final voicePlayerProvider = Provider.autoDispose<VoicePlayer>((ref) {
  final player = DeviceVoicePlayer();
  ref.onDispose(player.dispose);
  return player;
});

class DeviceVoicePlayer implements VoicePlayer {
  // Created on first use.
  AudioPlayer? _created;
  AudioPlayer get _player => _created ??= AudioPlayer();

  @override
  Stream<Duration> get position => _player.onPositionChanged;

  @override
  Stream<void> get completed => _player.onPlayerComplete;

  @override
  Future<void> play(String url) => _player.play(UrlSource(url));

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> stop() async => _created?.stop();

  @override
  Future<void> dispose() async {
    final player = _created;
    _created = null;
    await player?.dispose();
  }
}

@immutable
class VoicePlaybackState {
  const VoicePlaybackState({
    this.path,
    this.playing = false,
    this.position = Duration.zero,
  });

  /// Storage path of the voice message that is loaded, if any.
  final String? path;
  final bool playing;
  final Duration position;
}

final voicePlaybackProvider =
    NotifierProvider.autoDispose<VoicePlaybackController, VoicePlaybackState>(
      VoicePlaybackController.new,
    );

/// Playback shared by every voice message on screen, so starting one stops
/// the other. Stops when the conversation is closed.
class VoicePlaybackController extends Notifier<VoicePlaybackState> {
  late VoicePlayer _player;
  final _subscriptions = <StreamSubscription<void>>[];

  @override
  VoicePlaybackState build() {
    _player = ref.watch(voicePlayerProvider);
    ref.onDispose(() {
      for (final subscription in _subscriptions) {
        unawaited(subscription.cancel());
      }
      _subscriptions.clear();
    });
    return const VoicePlaybackState();
  }

  void _listen() {
    if (_subscriptions.isNotEmpty) return;
    _subscriptions
      ..add(
        _player.position.listen((position) {
          final current = state;
          if (current.path == null) return;
          state = VoicePlaybackState(
            path: current.path,
            playing: current.playing,
            position: position,
          );
        }),
      )
      ..add(
        _player.completed.listen((_) => state = const VoicePlaybackState()),
      );
  }

  /// Plays [path], or pauses/resumes it if it is the one already loaded.
  /// [resolveUrl] returns a link the player can open.
  Future<void> toggle(String path, Future<String> Function() resolveUrl) async {
    try {
      _listen();
      final current = state;
      if (current.path == path) {
        if (current.playing) {
          state = VoicePlaybackState(path: path, position: current.position);
          await _player.pause();
        } else {
          state = VoicePlaybackState(
            path: path,
            playing: true,
            position: current.position,
          );
          await _player.resume();
        }
        return;
      }

      state = VoicePlaybackState(path: path, playing: true);
      final url = await resolveUrl();
      // Another message may have been tapped while the link was loading.
      if (!ref.mounted || state.path != path) return;
      await _player.play(url);
    } catch (_) {
      if (ref.mounted && state.path == path) {
        state = const VoicePlaybackState();
      }
      rethrow;
    }
  }
}
