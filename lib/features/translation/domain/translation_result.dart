/// Backend provider that produced a [TranslationResult].
enum TranslationProvider {
  bypass('bypass'),
  cache('cache'),
  gemini('gemini'),
  googleGtx('google_gtx'),
  myMemory('mymemory'),
  fallback('fallback');

  const TranslationProvider(this.value);
  final String value;
}

/// Immutable output returned by [FreeTranslationEngine].
class TranslationResult {
  const TranslationResult({
    required this.originalText,
    required this.translatedText,
    required this.sourceLang,
    required this.targetLang,
    required this.provider,
  });

  final String originalText;
  final String translatedText;
  final String sourceLang;
  final String targetLang;
  final TranslationProvider provider;

  bool get isTranslated =>
      provider != TranslationProvider.fallback &&
      translatedText.trim().isNotEmpty &&
      translatedText.trim() != originalText.trim();

  TranslationResult copyWith({
    String? originalText,
    String? translatedText,
    String? sourceLang,
    String? targetLang,
    TranslationProvider? provider,
  }) {
    return TranslationResult(
      originalText: originalText ?? this.originalText,
      translatedText: translatedText ?? this.translatedText,
      sourceLang: sourceLang ?? this.sourceLang,
      targetLang: targetLang ?? this.targetLang,
      provider: provider ?? this.provider,
    );
  }
}
