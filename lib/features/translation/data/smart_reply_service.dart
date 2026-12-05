import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/env_config.dart';
import '../domain/language_locale_mapper.dart';
import 'free_translation_engine.dart';

/// One-tap contextual quick reply chip suggestion.
class SmartReplyOption {
  const SmartReplyOption({
    required this.text,
    required this.provider,
  });

  final String text;
  final String provider;
}

/// Zero-cost contextual Smart Reply generator:
/// 1) In-memory cache
/// 2) Optional Gemini 2.5 Flash-Lite REST (3.5s timeout)
/// 3) Free local intent-based suggestions (localized to user's language)
class SmartReplyService {
  SmartReplyService({
    this.translationEngine,
    http.Client? httpClient,
    String? geminiApiKey,
  })  : _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null,
        _geminiApiKey = (geminiApiKey ?? EnvConfig.geminiApiKey).trim();

  final FreeTranslationEngine? translationEngine;
  final http.Client _httpClient;
  final bool _ownsClient;
  final String _geminiApiKey;
  final Map<String, List<SmartReplyOption>> _cache = {};

  static const int _maxCacheEntries = 150;
  static const Duration _geminiTimeout = Duration(milliseconds: 3500);

  bool get isGeminiConfigured => _geminiApiKey.isNotEmpty;

  void dispose() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }

  void _saveCache(String key, List<SmartReplyOption> options) {
    if (_cache.length >= _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = options;
  }

  Future<List<SmartReplyOption>> suggestReplies({
    required String lastIncomingMessage,
    required String userLanguage,
    String? peerLanguage,
  }) async {
    final trimmed = lastIncomingMessage.trim();
    if (trimmed.isEmpty) return const [];

    final userLang = normalizeLanguageCode(userLanguage);
    final cacheKey = '$userLang|${trimmed.toLowerCase()}';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    if (isGeminiConfigured) {
      final aiReplies = await _tryGemini(
        incoming: trimmed,
        userLang: userLang,
      );
      if (aiReplies != null && aiReplies.isNotEmpty) {
        _saveCache(cacheKey, aiReplies);
        return aiReplies;
      }
    }

    final local = await _buildLocalReplies(trimmed, userLang);
    _saveCache(cacheKey, local);
    return local;
  }

  Future<List<SmartReplyOption>?> _tryGemini({
    required String incoming,
    required String userLang,
  }) async {
    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/'
        'gemini-2.5-flash-lite:generateContent?key=$_geminiApiKey',
      );
      final langName = languageDisplayName(userLang);
      final prompt =
          'Suggest 3 short, natural chat replies (2 to 6 words each) in '
          '$langName to respond to this incoming message:\n"$incoming"\n\n'
          'Return ONLY a valid JSON array of 3 strings.';

      final response = await _httpClient
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt},
                  ],
                },
              ],
              'generationConfig': {'temperature': 0.5},
            }),
          )
          .timeout(_geminiTimeout);

      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final bodyStr = utf8.decode(response.bodyBytes);
      final decoded = jsonDecode(bodyStr) as Map<String, dynamic>;
      final candidates = decoded['candidates'] as List?;
      if (candidates == null || candidates.isEmpty) return null;
      final content = (candidates.first as Map)['content'] as Map?;
      final parts = content?['parts'] as List?;
      if (parts == null || parts.isEmpty) return null;

      var raw = ((parts.first as Map)['text'] as String?)?.trim() ?? '';
      raw = raw.replaceAll(RegExp(r'^```(?:json)?|```$'), '').trim();
      final list = jsonDecode(raw);
      if (list is! List) return null;

      final options = list
          .map((item) => item.toString().trim())
          .where((s) => s.isNotEmpty)
          .take(3)
          .map((text) => SmartReplyOption(text: text, provider: 'gemini'))
          .toList();
      return options.isEmpty ? null : options;
    } catch (_) {
      return null;
    }
  }

  Future<List<SmartReplyOption>> _buildLocalReplies(
    String incoming,
    String userLang,
  ) async {
    final intent = _detectIntent(incoming);
    final nativeSet = _localizedSets[userLang]?[intent];
    if (nativeSet != null) {
      return nativeSet
          .map((t) => SmartReplyOption(text: t, provider: 'local'))
          .toList();
    }

    final englishSet = _localizedSets['en']![intent]!;
    if (userLang == 'en' || translationEngine == null) {
      return englishSet
          .map((t) => SmartReplyOption(text: t, provider: 'local'))
          .toList();
    }

    final translated = await Future.wait(
      englishSet.map((reply) async {
        final res = await translationEngine!.translate(
          text: reply,
          sourceLang: 'en',
          targetLang: userLang,
        );
        return SmartReplyOption(text: res.translatedText, provider: 'local');
      }),
    );
    return translated;
  }

  String _detectIntent(String text) {
    final lower = text.toLowerCase();
    if (_containsAny(lower, [
      'hi',
      'hello',
      'hey',
      'vanakkam',
      'வணக்கம்',
      'namaste',
      'konnichiwa',
      'こんにちは',
      'morning',
      'good night',
    ])) {
      return 'greeting';
    }
    if (_containsAny(lower, [
      'thank',
      'nandri',
      'நன்றி',
      'arigato',
      'dhanyavaad',
    ])) {
      return 'thanks';
    }
    if (_containsAny(lower, [
      'eat',
      'lunch',
      'dinner',
      'breakfast',
      'saptingala',
      'saptacha',
      'சாப்டீங்களா',
    ])) {
      return 'food';
    }
    if (lower.contains('?') ||
        _containsAny(lower, [
          'how',
          'what',
          'where',
          'when',
          'eppadi',
          'enna',
          'எப்படி',
          'என்ன',
          'எங்க',
        ])) {
      return 'question';
    }
    if (_containsAny(lower, [
      '📷',
      '🎤',
      '📍',
      'photo',
      'image',
      'location',
      'call',
    ])) {
      return 'media';
    }
    return 'general';
  }

  bool _containsAny(String source, List<String> terms) {
    for (final term in terms) {
      if (source.contains(term)) return true;
    }
    return false;
  }

  static const Map<String, Map<String, List<String>>> _localizedSets = {
    'ta': {
      'greeting': ['வணக்கம்! எப்படி இருக்கீங்க?', 'நல்லா இருக்கேன்!', 'சொல்லுங்க!'],
      'thanks': ['பரவாலங்க!', 'மகிழ்ச்சி 😊', 'எப்ப வேணா கேளுங்க!'],
      'food': ['சாப்டாச்சு, நீங்க?', 'இப்போதான் சாப்டேன்!', 'இன்னும் இல்ல, போறேன்'],
      'question': ['சரி, பாக்குறேன்', 'இப்போ சொல்றேன்', 'நல்லா இருக்கேன், நீங்க?'],
      'media': ['சூப்பரா இருக்கு! 👍', 'நல்லா வந்திருக்கு!', 'நன்றி பகிர்ந்ததுக்கு!'],
      'general': ['சரிங்க 👍', 'கண்டிப்பா!', 'அப்புறம் பேசலாம்'],
    },
    'en': {
      'greeting': ['Hey! How are you?', 'Doing great, thanks!', 'Good to hear from you!'],
      'thanks': ['You are welcome!', 'Happy to help 😊', 'Anytime!'],
      'food': ['Yes, just had it!', 'Not yet, going soon', 'What about you?'],
      'question': ['Sure, let me check', 'All good here!', 'Sounds good 👍'],
      'media': ['Looks awesome! 👍', 'Thanks for sharing!', 'Got it!'],
      'general': ['Sounds good 👍', 'Sure, count me in!', 'Talk to you soon!'],
    },
    'hi': {
      'greeting': ['नमस्ते! कैसे हैं आप?', 'मैं ठीक हूँ!', 'बताइए क्या हाल है?'],
      'thanks': ['कोई बात नहीं!', 'खुशी हुई 😊', 'कभी भी पूछिए!'],
      'food': ['हाँ, खा लिया!', 'अभी नहीं, बस जा रहा हूँ', 'आपने खाया?'],
      'question': ['ठीक है, देखता हूँ', 'सब बढ़िया है!', 'बिल्कुल 👍'],
      'media': ['बहुत बढ़िया! 👍', 'शेयर करने के लिए धन्यवाद!', 'समझ गया!'],
      'general': ['ठीक है 👍', 'ज़रूर!', 'बाद में बात करते हैं'],
    },
  };
}

final smartReplyServiceProvider = Provider<SmartReplyService>((ref) {
  final engine = ref.read(freeTranslationEngineProvider);
  final service = SmartReplyService(translationEngine: engine);
  ref.onDispose(service.dispose);
  return service;
});
