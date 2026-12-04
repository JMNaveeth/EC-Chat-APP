import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/env_config.dart';
import '../domain/language_locale_mapper.dart';
import '../domain/translation_result.dart';
import 'lru_translation_cache.dart';

/// Zero-cost hybrid translation engine:
/// 1) Same-language instant bypass
/// 2) In-memory LRU cache (500 entries)
/// 3) Optional Gemini 2.5 Flash-Lite REST (4s timeout)
/// 4) Free Google Translate GTX endpoint
/// 5) MyMemory public API fallback
/// 6) Graceful fallback to original text if offline
class FreeTranslationEngine {
  FreeTranslationEngine({
    http.Client? httpClient,
    String? geminiApiKey,
    int cacheCapacity = 500,
  })  : _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null,
        _geminiApiKey = (geminiApiKey ?? EnvConfig.geminiApiKey).trim(),
        _cache = LruTranslationCache(maxEntries: cacheCapacity);

  final http.Client _httpClient;
  final bool _ownsClient;
  final String _geminiApiKey;
  final LruTranslationCache _cache;

  static const Duration _geminiTimeout = Duration(seconds: 4);
  static const Duration _freeApiTimeout = Duration(seconds: 5);

  bool get isGeminiConfigured => _geminiApiKey.isNotEmpty;
  int get cacheLength => _cache.length;

  void clearCache() => _cache.clear();

  void dispose() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }

  Future<TranslationResult> translate({
    required String text,
    required String targetLang,
    String? sourceLang,
    bool forceGemini = false,
  }) async {
    final trimmed = text.trim();
    final target = normalizeLanguageCode(targetLang);
    final source = (sourceLang == null ||
            sourceLang.trim().isEmpty ||
            sourceLang.trim().toLowerCase() == 'auto')
        ? 'auto'
        : normalizeLanguageCode(sourceLang);

    if (trimmed.isEmpty) {
      return TranslationResult(
        originalText: text,
        translatedText: text,
        sourceLang: source == 'auto' ? target : source,
        targetLang: target,
        provider: TranslationProvider.bypass,
      );
    }

    // 1. Same-language instant bypass.
    if (source != 'auto' && source == target) {
      return TranslationResult(
        originalText: text,
        translatedText: text,
        sourceLang: source,
        targetLang: target,
        provider: TranslationProvider.bypass,
      );
    }

    // 2. In-memory LRU cache lookup.
    final cacheKey = '$source|$target|$trimmed';
    if (!forceGemini) {
      final cached = _cache.get(cacheKey);
      if (cached != null) {
        return cached.copyWith(provider: TranslationProvider.cache);
      }
    }

    // 3. Optional Gemini 2.5 Flash-Lite for colloquial / Tanglish / slang accuracy.
    if (isGeminiConfigured) {
      final geminiResult = await _tryGemini(
        originalText: text,
        trimmed: trimmed,
        source: source,
        target: target,
      );
      if (geminiResult != null) {
        _cache.put(cacheKey, geminiResult);
        return geminiResult;
      }
    }

    // 4. Free Google Translate GTX endpoint.
    final gtxResult = await _tryGoogleGtx(
      originalText: text,
      trimmed: trimmed,
      source: source,
      target: target,
    );
    if (gtxResult != null) {
      _cache.put(cacheKey, gtxResult);
      return gtxResult;
    }

    // 5. MyMemory public API fallback.
    final myMemoryResult = await _tryMyMemory(
      originalText: text,
      trimmed: trimmed,
      source: source,
      target: target,
    );
    if (myMemoryResult != null) {
      _cache.put(cacheKey, myMemoryResult);
      return myMemoryResult;
    }

    // 6. Graceful offline fallback.
    return TranslationResult(
      originalText: text,
      translatedText: text,
      sourceLang: source == 'auto' ? 'auto' : source,
      targetLang: target,
      provider: TranslationProvider.fallback,
    );
  }

  Future<TranslationResult?> _tryGemini({
    required String originalText,
    required String trimmed,
    required String source,
    required String target,
  }) async {
    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/'
        'gemini-2.5-flash-lite:generateContent?key=$_geminiApiKey',
      );
      final targetName = languageDisplayName(target);
      final sourceHint = source == 'auto'
          ? 'the detected source language (including Tanglish/romanized slang)'
          : languageDisplayName(source);

      final prompt =
          'Translate the following chat message from $sourceHint into natural '
          '$targetName. Preserve tone, colloquial meaning, names, and emojis. '
          'Return ONLY the translated text without quotes or explanations.\n\n'
          '$trimmed';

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
              'generationConfig': {'temperature': 0.2},
            }),
          )
          .timeout(_geminiTimeout);

      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final candidates = decoded['candidates'] as List?;
      if (candidates == null || candidates.isEmpty) return null;
      final content = (candidates.first as Map)['content'] as Map?;
      final parts = content?['parts'] as List?;
      if (parts == null || parts.isEmpty) return null;
      final translated = ((parts.first as Map)['text'] as String?)?.trim() ?? '';
      if (translated.isEmpty) return null;

      return TranslationResult(
        originalText: originalText,
        translatedText: translated,
        sourceLang: source,
        targetLang: target,
        provider: TranslationProvider.gemini,
      );
    } catch (_) {
      return null;
    }
  }

  Future<TranslationResult?> _tryGoogleGtx({
    required String originalText,
    required String trimmed,
    required String source,
    required String target,
  }) async {
    try {
      final uri = Uri.https('translate.googleapis.com', '/translate_a/single', {
        'client': 'gtx',
        'sl': source,
        'tl': target,
        'dt': 't',
        'q': trimmed,
      });
      final response = await _httpClient.get(uri).timeout(_freeApiTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) return null;

      final decoded = jsonDecode(response.body);
      if (decoded is! List || decoded.isEmpty || decoded[0] is! List) {
        return null;
      }

      final buffer = StringBuffer();
      for (final segment in decoded[0] as List) {
        if (segment is List && segment.isNotEmpty && segment[0] != null) {
          buffer.write(segment[0].toString());
        }
      }
      final translated = buffer.toString().trim();
      if (translated.isEmpty) return null;

      final detected = decoded.length > 2 && decoded[2] is String
          ? normalizeLanguageCode(decoded[2] as String)
          : source;

      return TranslationResult(
        originalText: originalText,
        translatedText: translated,
        sourceLang: detected,
        targetLang: target,
        provider: TranslationProvider.googleGtx,
      );
    } catch (_) {
      return null;
    }
  }

  Future<TranslationResult?> _tryMyMemory({
    required String originalText,
    required String trimmed,
    required String source,
    required String target,
  }) async {
    try {
      final langPair = '${source == 'auto' ? 'autodetect' : source}|$target';
      final uri = Uri.https('api.mymemory.translated.net', '/get', {
        'q': trimmed,
        'langpair': langPair,
      });
      final response = await _httpClient.get(uri).timeout(_freeApiTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) return null;

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final data = decoded['responseData'] as Map<String, dynamic>?;
      final translated = (data?['translatedText'] as String?)?.trim() ?? '';
      if (translated.isEmpty) return null;

      return TranslationResult(
        originalText: originalText,
        translatedText: translated,
        sourceLang: source,
        targetLang: target,
        provider: TranslationProvider.myMemory,
      );
    } catch (_) {
      return null;
    }
  }
}

final freeTranslationEngineProvider = Provider<FreeTranslationEngine>((ref) {
  final engine = FreeTranslationEngine();
  ref.onDispose(engine.dispose);
  return engine;
});
