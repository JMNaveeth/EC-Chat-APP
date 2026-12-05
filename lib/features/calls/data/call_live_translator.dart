import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/utils/uuid_v4.dart';
import '../../translation/data/free_translation_engine.dart';
import '../../translation/domain/language_locale_mapper.dart';
import '../domain/models/call_models.dart';

/// Real-time call speech-to-text, translation, and TTS dubbing coordinator.
/// Pauses local STT briefly while TTS speaks to avoid audio feedback loops.
class CallLiveTranslator {
  CallLiveTranslator({required this.engine});

  final FreeTranslationEngine engine;
  final SpeechToText _stt = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _isActive = false;
  bool _isSpeakingTts = false;
  bool _sttInitialized = false;
  String _myLanguage = 'en';
  String _peerLanguage = 'en';
  String _myUserId = '';
  void Function(CallSubtitleEntry entry)? _onTranslated;
  Timer? _ttsSafetyTimer;

  Future<void> startListening({
    required String myLanguage,
    required String peerLanguage,
    required String myUserId,
    required void Function(CallSubtitleEntry entry) onTranslated,
  }) async {
    _myLanguage = myLanguage;
    _peerLanguage = peerLanguage;
    _myUserId = myUserId;
    _onTranslated = onTranslated;
    _isActive = true;

    _tts.setCompletionHandler(() {
      _ttsSafetyTimer?.cancel();
      _isSpeakingTts = false;
      if (_isActive) {
        unawaited(_listenLoop());
      }
    });

    if (!_sttInitialized) {
      try {
        _sttInitialized = await _stt.initialize(
          onStatus: (status) {
            if ((status == 'done' || status == 'notListening') &&
                _isActive &&
                !_isSpeakingTts) {
              Future<void>.delayed(
                const Duration(milliseconds: 250),
                () {
                  if (_isActive && !_isSpeakingTts) {
                    unawaited(_listenLoop());
                  }
                },
              );
            }
          },
        );
      } catch (_) {
        _sttInitialized = false;
      }
    }

    if (_sttInitialized && !_isSpeakingTts) {
      await _listenLoop();
    }
  }

  Future<void> _listenLoop() async {
    if (!_isActive || !_sttInitialized || _isSpeakingTts || _stt.isListening) {
      return;
    }
    try {
      await _stt.listen(
        onResult: (res) {
          if (!res.finalResult) return;
          final spoken = res.recognizedWords.trim();
          if (spoken.isEmpty) return;
          unawaited(_translateRecognizedSpeech(spoken));
        },
        listenOptions: SpeechListenOptions(
          localeId: languageToSttLocale(_myLanguage),
          partialResults: false,
          listenMode: ListenMode.dictation,
          cancelOnError: false,
        ),
      );
    } catch (_) {}
  }

  Future<void> _translateRecognizedSpeech(String spoken) async {
    final watch = Stopwatch()..start();
    final result = await engine.translate(
      text: spoken,
      sourceLang: _myLanguage,
      targetLang: _peerLanguage,
    );
    watch.stop();

    if (!_isActive) return;
    _onTranslated?.call(
      CallSubtitleEntry(
        id: generateUuidV4(),
        senderId: _myUserId,
        originalText: spoken,
        translatedText: result.translatedText,
        sourceLang: result.sourceLang,
        targetLang: result.targetLang,
        latencyMs: watch.elapsedMilliseconds,
        sentAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Speaks translated incoming text in [myLanguage] while pausing local STT.
  Future<void> speakDubbed({
    required String text,
    required String myLanguage,
  }) async {
    final clean = text.trim();
    if (clean.isEmpty) return;

    _isSpeakingTts = true;
    if (_stt.isListening) {
      try {
        await _stt.stop();
      } catch (_) {}
    }

    _ttsSafetyTimer?.cancel();
    _ttsSafetyTimer = Timer(const Duration(seconds: 6), () {
      _isSpeakingTts = false;
      if (_isActive) unawaited(_listenLoop());
    });

    try {
      await _tts.setLanguage(languageToTtsLocale(myLanguage));
      await _tts.speak(clean);
    } catch (_) {
      _ttsSafetyTimer?.cancel();
      _isSpeakingTts = false;
      if (_isActive) unawaited(_listenLoop());
    }
  }

  Future<void> stopListening() async {
    _isActive = false;
    _ttsSafetyTimer?.cancel();
    try {
      await _stt.stop();
    } catch (_) {}
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stopListening();
    try {
      await _stt.cancel();
    } catch (_) {}
  }
}
