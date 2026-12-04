import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../translation/domain/language_locale_mapper.dart';

/// Result returned when finishing a voice-note recording with optional live transcript.
class RecordedVoiceNote {
  const RecordedVoiceNote({
    required this.bytes,
    required this.localPath,
    required this.transcript,
  });

  final Uint8List bytes;
  final String localPath;
  final String transcript;
}

/// Encapsulates `record` audio capture + `speech_to_text` live transcription.
class VoiceRecorderHelper {
  final AudioRecorder _recorder = AudioRecorder();
  final SpeechToText _stt = SpeechToText();

  String _liveTranscript = '';
  bool _sttActive = false;

  Future<void> start({
    required String preferredLanguage,
    required void Function(String partialTranscript) onTranscriptChanged,
  }) async {
    if (kIsWeb) {
      throw UnsupportedError(
        'Voice recording is supported on mobile/desktop builds.',
      );
    }
    final granted = await _recorder.hasPermission();
    if (!granted) {
      throw StateError('Microphone permission denied.');
    }

    _liveTranscript = '';
    final dir = await getTemporaryDirectory();
    final outPath = p.join(
      dir.path,
      'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
    );
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: outPath,
    );

    // Best-effort live transcription using the user's STT locale.
    try {
      final ready = await _stt.initialize();
      if (ready) {
        _sttActive = true;
        await _stt.listen(
          onResult: (res) {
            _liveTranscript = res.recognizedWords.trim();
            onTranscriptChanged(_liveTranscript);
          },
          listenOptions: SpeechListenOptions(
            localeId: languageToSttLocale(preferredLanguage),
            partialResults: true,
            listenMode: ListenMode.dictation,
            cancelOnError: false,
          ),
        );
      }
    } catch (_) {
      _sttActive = false;
    }
  }

  Future<RecordedVoiceNote?> stop({required bool send}) async {
    if (_sttActive) {
      try {
        await _stt.stop();
      } catch (_) {}
      _sttActive = false;
    }

    final path = await _recorder.stop();
    final transcript = _liveTranscript.trim();
    _liveTranscript = '';

    if (!send || path == null || path.isEmpty) return null;
    final file = File(path);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    return RecordedVoiceNote(
      bytes: bytes,
      localPath: path,
      transcript: transcript,
    );
  }

  void dispose() {
    _stt.cancel();
    _recorder.dispose();
  }
}
