import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../../core/constants/app_languages.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../../core/widgets/language_picker_sheet.dart';
import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../data/free_translation_engine.dart';
import '../../domain/language_locale_mapper.dart';
import '../../domain/translation_result.dart';
import '../widgets/translation_result_card.dart';

/// Interactive multilingual translator tab with STT mic input, Gemini/GTX/MyMemory
/// hybrid translation, and BCP-47 TTS playback.
class TranslationScreen extends ConsumerStatefulWidget {
  const TranslationScreen({super.key});

  @override
  ConsumerState<TranslationScreen> createState() => _TranslationScreenState();
}

class _TranslationScreenState extends ConsumerState<TranslationScreen> {
  final TextEditingController _inputController = TextEditingController();
  final SpeechToText _stt = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  String _sourceCode = 'ta';
  String _targetCode = 'en';
  bool _isTranslating = false;
  bool _isListening = false;
  TranslationResult? _result;

  @override
  void initState() {
    super.initState();
    final preferred = ref.read(authNotifierProvider).profile?.preferredLanguage;
    if (preferred != null && preferred.isNotEmpty) {
      _targetCode = normalizeLanguageCode(preferred);
      _sourceCode = _targetCode == 'en' ? 'ta' : 'en';
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    _stt.cancel();
    _tts.stop();
    super.dispose();
  }

  Future<void> _pickLanguage({required bool isSource}) async {
    final chosen = await showLanguagePickerSheet(
      context,
      selectedCode: isSource ? _sourceCode : _targetCode,
    );
    if (chosen == null || !mounted) return;
    setState(() {
      if (isSource) {
        _sourceCode = chosen.code;
      } else {
        _targetCode = chosen.code;
      }
    });
  }

  void _swapLanguages() {
    setState(() {
      final prev = _sourceCode;
      _sourceCode = _targetCode;
      _targetCode = prev;
      if (_result != null && _result!.translatedText.isNotEmpty) {
        _inputController.text = _result!.translatedText;
        _result = null;
      }
    });
  }

  Future<void> _translate({bool forceGemini = false}) async {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    setState(() => _isTranslating = true);
    final result = await ref.read(freeTranslationEngineProvider).translate(
          text: text,
          sourceLang: _sourceCode,
          targetLang: _targetCode,
          forceGemini: forceGemini,
        );
    if (!mounted) return;
    setState(() {
      _isTranslating = false;
      _result = result;
    });
  }

  Future<void> _toggleListening() async {
    if (_isListening) {
      await _stt.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }
    try {
      final ready = await _stt.initialize();
      if (!ready) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Speech recognition unavailable.')),
          );
        }
        return;
      }
      setState(() => _isListening = true);
      await _stt.listen(
        onResult: (res) {
          if (!mounted) return;
          _inputController.text = res.recognizedWords;
          if (res.finalResult) {
            setState(() => _isListening = false);
            _translate();
          }
        },
        listenOptions: SpeechListenOptions(
          localeId: languageToSttLocale(_sourceCode),
          partialResults: true,
          listenMode: ListenMode.dictation,
          cancelOnError: false,
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _isListening = false);
    }
  }

  Future<void> _speakResult() async {
    final text = _result?.translatedText.trim() ?? '';
    if (text.isEmpty) return;
    try {
      await _tts.setLanguage(languageToTtsLocale(_targetCode));
      await _tts.speak(text);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final src = languageByCode(_sourceCode);
    final dst = languageByCode(_targetCode);
    final engine = ref.watch(freeTranslationEngineProvider);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TranslationLanguageBar(
          source: src,
          target: dst,
          onPickSource: () => _pickLanguage(isSource: true),
          onPickTarget: () => _pickLanguage(isSource: false),
          onSwap: _swapLanguages,
        ),
        const SizedBox(height: 14),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _inputController,
                minLines: 3,
                maxLines: 6,
                decoration: InputDecoration(
                  hintText: 'Type or speak in ${src.name}...',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton.filledTonal(
                    tooltip: _isListening ? 'Stop listening' : 'Voice input',
                    onPressed: _toggleListening,
                    icon: Icon(
                      _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                      color: _isListening ? AppColors.rose : AppColors.cyan,
                    ),
                  ),
                  const Spacer(),
                  if (engine.isGeminiConfigured)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: OutlinedButton.icon(
                        onPressed: _isTranslating
                            ? null
                            : () => _translate(forceGemini: true),
                        icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                        label: const Text('Smart AI'),
                      ),
                    ),
                  FilledButton.icon(
                    onPressed: _isTranslating ? null : () => _translate(),
                    icon: _isTranslating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.translate_rounded, size: 18),
                    label: const Text('Translate'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_result != null) ...[
          const SizedBox(height: 14),
          TranslationResultCard(
            target: dst,
            result: _result!,
            onSpeak: _speakResult,
          ),
        ],
      ],
    );
  }
}
