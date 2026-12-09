import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class RecordedVoice {
  const RecordedVoice({
    required this.bytes,
    required this.extension,
    required this.contentType,
  });

  final Uint8List bytes;
  final String extension;
  final String contentType;
}

/// Thrown when the microphone cannot be used (usually: permission refused).
class MicrophoneUnavailable implements Exception {
  const MicrophoneUnavailable();
}

/// Records one voice message at a time from the microphone.
abstract class VoiceRecorder {
  /// Starts recording. Throws [MicrophoneUnavailable] without permission.
  Future<void> start();

  /// Stops and returns the recording, or null if nothing was captured.
  Future<RecordedVoice?> stop();

  /// Stops and throws the recording away.
  Future<void> cancel();

  Future<void> dispose();
}

final voiceRecorderProvider = Provider.autoDispose<VoiceRecorder>((ref) {
  final recorder = DeviceVoiceRecorder();
  ref.onDispose(recorder.dispose);
  return recorder;
});

class DeviceVoiceRecorder implements VoiceRecorder {
  // Created on first use so nothing touches the microphone until asked.
  AudioRecorder? _recorder;
  _Format _format = _formats.first;

  // Tried in order; the first one this device or browser can record wins.
  static const _formats = [
    _Format(AudioEncoder.aacLc, 'm4a', 'audio/mp4'),
    _Format(AudioEncoder.opus, 'webm', 'audio/webm'),
    _Format(AudioEncoder.wav, 'wav', 'audio/wav'),
  ];

  @override
  Future<void> start() async {
    final recorder = _recorder ??= AudioRecorder();
    if (!await recorder.hasPermission()) throw const MicrophoneUnavailable();

    _format = _formats.last;
    for (final format in _formats) {
      if (await recorder.isEncoderSupported(format.encoder)) {
        _format = format;
        break;
      }
    }

    // Browsers keep the recording in memory; elsewhere it goes to one
    // temporary file that the next recording overwrites.
    var path = '';
    if (!kIsWeb) {
      final directory = await getTemporaryDirectory();
      path = '${directory.path}/voice_message.${_format.extension}';
    }

    await recorder.start(
      RecordConfig(encoder: _format.encoder, numChannels: 1, bitRate: 64000),
      path: path,
    );
  }

  @override
  Future<RecordedVoice?> stop() async {
    final path = await _recorder?.stop();
    if (path == null || path.isEmpty) return null;
    final bytes = await XFile(path).readAsBytes();
    if (bytes.isEmpty) return null;
    return RecordedVoice(
      bytes: bytes,
      extension: _format.extension,
      contentType: _format.contentType,
    );
  }

  @override
  Future<void> cancel() async {
    await _recorder?.cancel();
  }

  @override
  Future<void> dispose() async {
    final recorder = _recorder;
    _recorder = null;
    await recorder?.dispose();
  }
}

class _Format {
  const _Format(this.encoder, this.extension, this.contentType);

  final AudioEncoder encoder;
  final String extension;
  final String contentType;
}
