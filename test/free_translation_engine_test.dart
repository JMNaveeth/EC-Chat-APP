import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:ec_chat/features/translation/data/free_translation_engine.dart';
import 'package:ec_chat/features/translation/data/lru_translation_cache.dart';
import 'package:ec_chat/features/translation/domain/language_locale_mapper.dart';
import 'package:ec_chat/features/translation/domain/translation_result.dart';

void main() {
  group('LanguageLocaleMapper', () {
    test('normalizes ISO codes, locales, and full language names', () {
      expect(normalizeLanguageCode('TA'), 'ta');
      expect(normalizeLanguageCode('ta-IN'), 'ta');
      expect(normalizeLanguageCode('ta_IN'), 'ta');
      expect(normalizeLanguageCode('Tamil'), 'ta');
      expect(normalizeLanguageCode('தமிழ்'), 'ta');
      expect(normalizeLanguageCode('Japanese'), 'ja');
      expect(normalizeLanguageCode('zh-CN'), 'zh');
      expect(normalizeLanguageCode('auto'), 'auto');
      expect(normalizeLanguageCode('unknown-lang'), 'en');
    });

    test('maps all 17+ required languages to STT and BCP-47 TTS locales', () {
      const expected = <String, (String, String)>{
        'ta': ('ta_IN', 'ta-IN'),
        'en': ('en_US', 'en-US'),
        'hi': ('hi_IN', 'hi-IN'),
        'te': ('te_IN', 'te-IN'),
        'kn': ('kn_IN', 'kn-IN'),
        'ml': ('ml_IN', 'ml-IN'),
        'si': ('si_LK', 'si-LK'),
        'es': ('es_ES', 'es-ES'),
        'fr': ('fr_FR', 'fr-FR'),
        'de': ('de_DE', 'de-DE'),
        'it': ('it_IT', 'it-IT'),
        'pt': ('pt_BR', 'pt-BR'),
        'ru': ('ru_RU', 'ru-RU'),
        'ja': ('ja_JP', 'ja-JP'),
        'ko': ('ko_KR', 'ko-KR'),
        'zh': ('zh_CN', 'zh-CN'),
        'ar': ('ar_SA', 'ar-SA'),
      };

      for (final entry in expected.entries) {
        expect(languageToSttLocale(entry.key), entry.value.$1);
        expect(languageToTtsLocale(entry.key), entry.value.$2);
      }
    });
  });

  group('LruTranslationCache', () {
    test('evicts least-recently-used entry at capacity', () {
      final cache = LruTranslationCache(maxEntries: 2);
      const r1 = TranslationResult(
        originalText: 'a',
        translatedText: 'a1',
        sourceLang: 'en',
        targetLang: 'ta',
        provider: TranslationProvider.googleGtx,
      );
      const r2 = TranslationResult(
        originalText: 'b',
        translatedText: 'b1',
        sourceLang: 'en',
        targetLang: 'ta',
        provider: TranslationProvider.googleGtx,
      );
      const r3 = TranslationResult(
        originalText: 'c',
        translatedText: 'c1',
        sourceLang: 'en',
        targetLang: 'ta',
        provider: TranslationProvider.googleGtx,
      );

      cache.put('k1', r1);
      cache.put('k2', r2);
      // Access k1 so k2 becomes LRU.
      expect(cache.get('k1')?.translatedText, 'a1');
      cache.put('k3', r3);

      expect(cache.length, 2);
      expect(cache.get('k2'), isNull);
      expect(cache.get('k1')?.translatedText, 'a1');
      expect(cache.get('k3')?.translatedText, 'c1');
    });
  });

  group('FreeTranslationEngine', () {
    test('bypasses immediately when source and target languages match', () async {
      var networkCalls = 0;
      final client = MockClient((_) async {
        networkCalls++;
        return http.Response('', 500);
      });
      final engine = FreeTranslationEngine(
        httpClient: client,
        geminiApiKey: 'test-key',
      );

      final result = await engine.translate(
        text: 'வணக்கம்',
        sourceLang: 'ta-IN',
        targetLang: 'Tamil',
      );

      expect(result.provider, TranslationProvider.bypass);
      expect(result.translatedText, 'வணக்கம்');
      expect(networkCalls, 0);
    });

    test('uses Gemini first when configured, then caches hit in LRU', () async {
      var calls = 0;
      final client = MockClient((req) async {
        calls++;
        expect(req.url.host, 'generativelanguage.googleapis.com');
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'How are you, buddy?'},
                  ],
                },
              },
            ],
          }),
          200,
        );
      });

      final engine = FreeTranslationEngine(
        httpClient: client,
        geminiApiKey: 'fake-gemini-key',
      );

      final first = await engine.translate(
        text: 'Eppadi irukka machi?',
        sourceLang: 'ta',
        targetLang: 'en',
      );
      expect(first.provider, TranslationProvider.gemini);
      expect(first.translatedText, 'How are you, buddy?');
      expect(calls, 1);

      final second = await engine.translate(
        text: 'Eppadi irukka machi?',
        sourceLang: 'ta',
        targetLang: 'en',
      );
      expect(second.provider, TranslationProvider.cache);
      expect(second.translatedText, 'How are you, buddy?');
      expect(calls, 1);

      final forced = await engine.translate(
        text: 'Eppadi irukka machi?',
        sourceLang: 'ta',
        targetLang: 'en',
        forceGemini: true,
      );
      expect(forced.provider, TranslationProvider.gemini);
      expect(calls, 2);
    });

    test('falls back Gemini -> GTX -> MyMemory -> offline original', () async {
      // 1. Gemini fails -> GTX succeeds
      final gtxClient = MockClient((req) async {
        if (req.url.host == 'generativelanguage.googleapis.com') {
          return http.Response('err', 503);
        }
        if (req.url.host == 'translate.googleapis.com') {
          return http.Response(
            jsonEncode([
              [
                ['Vanakkam', 'Hello', null, null],
              ],
              null,
              'en',
            ]),
            200,
          );
        }
        return http.Response('', 500);
      });
      final gtxEngine = FreeTranslationEngine(
        httpClient: gtxClient,
        geminiApiKey: 'fake-key',
      );
      final gtxRes = await gtxEngine.translate(text: 'Hello', targetLang: 'ta');
      expect(gtxRes.provider, TranslationProvider.googleGtx);
      expect(gtxRes.translatedText, 'Vanakkam');
      expect(gtxRes.sourceLang, 'en');

      // 2. GTX fails -> MyMemory succeeds
      final myMemClient = MockClient((req) async {
        if (req.url.host == 'api.mymemory.translated.net') {
          return http.Response(
            jsonEncode({
              'responseData': {'translatedText': 'Bonjour'},
            }),
            200,
          );
        }
        return http.Response('', 502);
      });
      final myMemEngine = FreeTranslationEngine(
        httpClient: myMemClient,
        geminiApiKey: '',
      );
      final myMemRes = await myMemEngine.translate(
        text: 'Hello',
        sourceLang: 'en',
        targetLang: 'fr',
      );
      expect(myMemRes.provider, TranslationProvider.myMemory);
      expect(myMemRes.translatedText, 'Bonjour');

      // 3. All fail -> graceful fallback to original text
      final offlineEngine = FreeTranslationEngine(
        httpClient: MockClient((_) async => http.Response('', 500)),
        geminiApiKey: '',
      );
      final offlineRes = await offlineEngine.translate(
        text: 'Stay safe',
        targetLang: 'ta',
      );
      expect(offlineRes.provider, TranslationProvider.fallback);
      expect(offlineRes.translatedText, 'Stay safe');
    });
  });
}
