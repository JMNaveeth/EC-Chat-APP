import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/env_config.dart';

/// Result of converting Romanized Tanglish text into Tamil script (தமிழ்).
class TanglishResult {
  const TanglishResult({
    required this.originalText,
    required this.tamilText,
    required this.provider,
  });

  final String originalText;
  final String tamilText;
  final String provider;
}

/// Zero-cost Tanglish → தமிழ் transliterator:
/// 1) In-memory cache
/// 2) Optional Gemini 2.5 Flash-Lite (for natural colloquial Tamil)
/// 3) Free Google Input Tools transliteration API (`ta-t-i0-und`)
/// 4) Local offline phonetic dictionary fallback
class TanglishConverterService {
  TanglishConverterService({
    http.Client? httpClient,
    String? geminiApiKey,
  })  : _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null,
        _geminiApiKey = (geminiApiKey ?? EnvConfig.geminiApiKey).trim();

  final http.Client _httpClient;
  final bool _ownsClient;
  final String _geminiApiKey;
  final Map<String, String> _cache = {};

  static final RegExp _latinWordRegex = RegExp(r'[A-Za-z]+');
  static const int _maxCacheEntries = 300;
  static const Duration _geminiTimeout = Duration(milliseconds: 3500);
  static const Duration _inputToolsTimeout = Duration(seconds: 4);

  bool get isGeminiConfigured => _geminiApiKey.isNotEmpty;

  void dispose() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }

  void _saveCache(String key, String value) {
    if (_cache.length >= _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = value;
  }

  Future<TanglishResult> convert(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || !_latinWordRegex.hasMatch(trimmed)) {
      return TanglishResult(
        originalText: text,
        tamilText: text,
        provider: 'unchanged',
      );
    }

    final cacheKey = trimmed.toLowerCase();
    final cached = _cache[cacheKey];
    if (cached != null) {
      return TanglishResult(
        originalText: text,
        tamilText: cached,
        provider: 'cache',
      );
    }

    if (isGeminiConfigured) {
      final gemini = await _tryGemini(trimmed);
      if (gemini != null) {
        _saveCache(cacheKey, gemini);
        return TanglishResult(
          originalText: text,
          tamilText: gemini,
          provider: 'gemini',
        );
      }
    }

    final inputTools = await _tryGoogleInputTools(trimmed);
    if (inputTools != null) {
      _saveCache(cacheKey, inputTools);
      return TanglishResult(
        originalText: text,
        tamilText: inputTools,
        provider: 'google_input_tools',
      );
    }

    final offline = _applyOfflineDictionary(trimmed);
    if (offline != null) {
      _saveCache(cacheKey, offline);
      return TanglishResult(
        originalText: text,
        tamilText: offline,
        provider: 'offline_dict',
      );
    }

    return TanglishResult(
      originalText: text,
      tamilText: text,
      provider: 'unchanged',
    );
  }

  Future<String?> _tryGemini(String trimmed) async {
    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/'
        'gemini-2.5-flash-lite:generateContent?key=$_geminiApiKey',
      );
      final prompt =
          'Convert this Tanglish (Romanized Tamil chat) sentence into natural '
          'Tamil script (தமிழ்). Keep numbers, names, and emojis intact. '
          'Return ONLY the converted Tamil text.\n\n$trimmed';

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
              'generationConfig': {'temperature': 0.1},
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
      final out = ((parts.first as Map)['text'] as String?)?.trim() ?? '';
      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _tryGoogleInputTools(String trimmed) async {
    try {
      final uri = Uri.https('inputtools.google.com', '/request', {
        'text': trimmed,
        'itc': 'ta-t-i0-und',
        'num': '1',
        'cp': '0',
        'cs': '1',
        'ie': 'utf-8',
        'oe': 'utf-8',
      });
      final response = await _httpClient.get(uri).timeout(_inputToolsTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) return null;

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List ||
          decoded.length < 2 ||
          decoded[0] != 'SUCCESS' ||
          decoded[1] is! List) {
        return null;
      }

      final buffer = StringBuffer();
      for (final seg in decoded[1] as List) {
        if (seg is List && seg.length >= 2 && seg[1] is List) {
          final choices = seg[1] as List;
          if (choices.isNotEmpty && choices.first != null) {
            if (buffer.isNotEmpty) buffer.write(' ');
            buffer.write(choices.first.toString());
          }
        }
      }
      final result = buffer.toString().trim();
      return result.isEmpty ? null : result;
    } catch (_) {
      return null;
    }
  }

  String? _applyOfflineDictionary(String text) {
    var replacedAny = false;
    final converted = text.replaceAllMapped(_latinWordRegex, (match) {
      final word = match.group(0)!;
      final mapped = _offlineTanglishMap[word.toLowerCase()];
      if (mapped != null) {
        replacedAny = true;
        return mapped;
      }
      return word;
    });
    return replacedAny ? converted : null;
  }

  static const Map<String, String> _offlineTanglishMap = {
    'vanakkam': 'வணக்கம்',
    'eppadi': 'எப்படி',
    'irukka': 'இருக்க',
    'irukinga': 'இருக்கீங்க',
    'irukken': 'இருக்கேன்',
    'nalla': 'நல்லா',
    'naan': 'நான்',
    'nee': 'நீ',
    'neenga': 'நீங்க',
    'enna': 'என்ன',
    'panra': 'பண்ற',
    'panringa': 'பண்றீங்க',
    'sari': 'சரி',
    'seri': 'சரி',
    'nandri': 'நன்றி',
    'machi': 'மச்சி',
    'machan': 'மச்சான்',
    'anna': 'அண்ணா',
    'akka': 'அக்கா',
    'amma': 'அம்மா',
    'appa': 'அப்பா',
    'veetuku': 'வீட்டுக்கு',
    'poren': 'போறேன்',
    'varen': 'வரேன்',
    'varren': 'வரேன்',
    'vaa': 'வா',
    'vaanga': 'வாங்க',
    'po': 'போ',
    'ponga': 'போங்க',
    'saptingala': 'சாப்டீங்களா',
    'saptacha': 'சாப்டாச்சா',
    'saptu': 'சாப்டு',
    'aama': 'ஆமா',
    'illa': 'இல்ல',
    'illai': 'இல்லை',
    'kalai': 'காலை',
    'iravu': 'இரவு',
    'pesalam': 'பேசலாம்',
    'apram': 'அப்புறம்',
    'appuram': 'அப்புறம்',
    'sollu': 'சொல்லு',
    'sollunga': 'சொல்லுங்க',
    'enga': 'எங்க',
    'eppo': 'எப்போ',
    'yaaru': 'யாரு',
    'romba': 'ரொம்ப',
    'nalaiku': 'நாளைக்கு',
    'innaiku': 'இன்னைக்கு',
    'kandippa': 'கண்டிப்பா',
    'pakkalam': 'பார்க்கலாம்',
    'puriyala': 'புரியல',
    'theriyala': 'தெரியல',
    'theriyum': 'தெரியும்',
    'paravala': 'பரவால',
    'super': 'சூப்பர்',
    'ok': 'ஓகே',
    'da': 'டா',
    'di': 'டி',
    'nanba': 'நண்பா',
    'thambi': 'தம்பி',
    'thangachi': 'தங்கச்சி',
    'poitu': 'போயிட்டு',
    'inga': 'இங்க',
    'anga': 'அங்க',
    'ippo': 'இப்போ',
  };
}

final tanglishConverterServiceProvider =
    Provider<TanglishConverterService>((ref) {
  final service = TanglishConverterService();
  ref.onDispose(service.dispose);
  return service;
});
