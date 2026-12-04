/// Locale descriptor mapping an ISO code to STT and BCP-47 TTS locales.
class LanguageLocaleSpec {
  const LanguageLocaleSpec({
    required this.code,
    required this.displayName,
    required this.sttLocale,
    required this.ttsLocale,
  });

  final String code;
  final String displayName;
  final String sttLocale;
  final String ttsLocale;
}

/// Complete locale mappings for all 18 supported languages.
const Map<String, LanguageLocaleSpec> kLanguageLocaleSpecs = {
  'en': LanguageLocaleSpec(
    code: 'en',
    displayName: 'English',
    sttLocale: 'en_US',
    ttsLocale: 'en-US',
  ),
  'ta': LanguageLocaleSpec(
    code: 'ta',
    displayName: 'Tamil',
    sttLocale: 'ta_IN',
    ttsLocale: 'ta-IN',
  ),
  'hi': LanguageLocaleSpec(
    code: 'hi',
    displayName: 'Hindi',
    sttLocale: 'hi_IN',
    ttsLocale: 'hi-IN',
  ),
  'te': LanguageLocaleSpec(
    code: 'te',
    displayName: 'Telugu',
    sttLocale: 'te_IN',
    ttsLocale: 'te-IN',
  ),
  'kn': LanguageLocaleSpec(
    code: 'kn',
    displayName: 'Kannada',
    sttLocale: 'kn_IN',
    ttsLocale: 'kn-IN',
  ),
  'ml': LanguageLocaleSpec(
    code: 'ml',
    displayName: 'Malayalam',
    sttLocale: 'ml_IN',
    ttsLocale: 'ml-IN',
  ),
  'si': LanguageLocaleSpec(
    code: 'si',
    displayName: 'Sinhala',
    sttLocale: 'si_LK',
    ttsLocale: 'si-LK',
  ),
  'es': LanguageLocaleSpec(
    code: 'es',
    displayName: 'Spanish',
    sttLocale: 'es_ES',
    ttsLocale: 'es-ES',
  ),
  'fr': LanguageLocaleSpec(
    code: 'fr',
    displayName: 'French',
    sttLocale: 'fr_FR',
    ttsLocale: 'fr-FR',
  ),
  'de': LanguageLocaleSpec(
    code: 'de',
    displayName: 'German',
    sttLocale: 'de_DE',
    ttsLocale: 'de-DE',
  ),
  'it': LanguageLocaleSpec(
    code: 'it',
    displayName: 'Italian',
    sttLocale: 'it_IT',
    ttsLocale: 'it-IT',
  ),
  'pt': LanguageLocaleSpec(
    code: 'pt',
    displayName: 'Portuguese',
    sttLocale: 'pt_BR',
    ttsLocale: 'pt-BR',
  ),
  'ru': LanguageLocaleSpec(
    code: 'ru',
    displayName: 'Russian',
    sttLocale: 'ru_RU',
    ttsLocale: 'ru-RU',
  ),
  'ja': LanguageLocaleSpec(
    code: 'ja',
    displayName: 'Japanese',
    sttLocale: 'ja_JP',
    ttsLocale: 'ja-JP',
  ),
  'ko': LanguageLocaleSpec(
    code: 'ko',
    displayName: 'Korean',
    sttLocale: 'ko_KR',
    ttsLocale: 'ko-KR',
  ),
  'zh': LanguageLocaleSpec(
    code: 'zh',
    displayName: 'Chinese',
    sttLocale: 'zh_CN',
    ttsLocale: 'zh-CN',
  ),
  'ar': LanguageLocaleSpec(
    code: 'ar',
    displayName: 'Arabic',
    sttLocale: 'ar_SA',
    ttsLocale: 'ar-SA',
  ),
  'ur': LanguageLocaleSpec(
    code: 'ur',
    displayName: 'Urdu',
    sttLocale: 'ur_PK',
    ttsLocale: 'ur-PK',
  ),
};

const Map<String, String> _languageNameAliases = {
  'english': 'en',
  'tamil': 'ta',
  'தமிழ்': 'ta',
  'hindi': 'hi',
  'हिन्दी': 'hi',
  'telugu': 'te',
  'తెలుగు': 'te',
  'kannada': 'kn',
  'ಕನ್ನಡ': 'kn',
  'malayalam': 'ml',
  'മലയാളം': 'ml',
  'sinhala': 'si',
  'සිංහල': 'si',
  'spanish': 'es',
  'español': 'es',
  'french': 'fr',
  'français': 'fr',
  'german': 'de',
  'deutsch': 'de',
  'italian': 'it',
  'italiano': 'it',
  'portuguese': 'pt',
  'português': 'pt',
  'russian': 'ru',
  'русский': 'ru',
  'japanese': 'ja',
  '日本語': 'ja',
  'korean': 'ko',
  '한국어': 'ko',
  'chinese': 'zh',
  'mandarin': 'zh',
  '中文': 'zh',
  'arabic': 'ar',
  'العربية': 'ar',
  'urdu': 'ur',
  'اردو': 'ur',
};

/// Normalizes ISO codes, BCP-47 locales (`ta-IN`, `zh_CN`), and full names
/// (`Tamil`, `Japanese`) to a canonical 2-letter code (or `'auto'`).
String normalizeLanguageCode(String? raw) {
  final cleaned = (raw ?? '').trim().toLowerCase();
  if (cleaned.isEmpty) return 'en';
  if (cleaned == 'auto') return 'auto';

  final alias = _languageNameAliases[cleaned];
  if (alias != null) return alias;

  final base = cleaned.split(RegExp(r'[-_]')).first;
  if (kLanguageLocaleSpecs.containsKey(base)) {
    return base;
  }
  return 'en';
}

/// Maps a language code/name to its Speech-To-Text locale (e.g. `ta_IN`).
String languageToSttLocale(String code) {
  final normalized = normalizeLanguageCode(code);
  return (kLanguageLocaleSpecs[normalized] ?? kLanguageLocaleSpecs['en']!)
      .sttLocale;
}

/// Maps a language code/name to its BCP-47 Text-To-Speech locale (e.g. `ta-IN`).
String languageToTtsLocale(String code) {
  final normalized = normalizeLanguageCode(code);
  return (kLanguageLocaleSpecs[normalized] ?? kLanguageLocaleSpecs['en']!)
      .ttsLocale;
}

/// Returns the English display name for a normalized language code.
String languageDisplayName(String code) {
  final normalized = normalizeLanguageCode(code);
  return (kLanguageLocaleSpecs[normalized] ?? kLanguageLocaleSpecs['en']!)
      .displayName;
}
