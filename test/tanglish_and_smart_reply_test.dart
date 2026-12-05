import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:ec_chat/features/translation/data/smart_reply_service.dart';
import 'package:ec_chat/features/translation/data/tanglish_converter_service.dart';

void main() {
  group('TanglishConverterService', () {
    test('uses offline dictionary fallback when HTTP fails', () async {
      final client = MockClient((_) async => http.Response('error', 500));
      final service = TanglishConverterService(
        httpClient: client,
        geminiApiKey: '',
      );

      final result = await service.convert('vanakkam machi eppadi irukka');
      expect(result.provider, 'offline_dict');
      expect(result.tamilText, 'வணக்கம் மச்சி எப்படி இருக்க');
      service.dispose();
    });

    test('parses Google Input Tools transliteration and caches repeated calls',
        () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        expect(request.url.host, 'inputtools.google.com');
        return http.Response(
          jsonEncode([
            'SUCCESS',
            [
              [
                'vanakkam',
                ['வணக்கம்'],
              ],
            ],
          ]),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = TanglishConverterService(
        httpClient: client,
        geminiApiKey: '',
      );

      final first = await service.convert('vanakkam');
      expect(first.provider, 'google_input_tools');
      expect(first.tamilText, 'வணக்கம்');

      final second = await service.convert('vanakkam');
      expect(second.provider, 'cache');
      expect(second.tamilText, 'வணக்கம்');
      expect(calls, 1);
      service.dispose();
    });

    test('uses Gemini API when geminiApiKey is configured', () async {
      final client = MockClient((request) async {
        expect(request.url.host, 'generativelanguage.googleapis.com');
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'நான் வீட்டுக்கு போறேன்'},
                  ],
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = TanglishConverterService(
        httpClient: client,
        geminiApiKey: 'test-key',
      );

      final result = await service.convert('naan veetuku poren');
      expect(result.provider, 'gemini');
      expect(result.tamilText, 'நான் வீட்டுக்கு போறேன்');
      service.dispose();
    });

    test('returns unchanged for already-Tamil text', () async {
      final service = TanglishConverterService(geminiApiKey: '');
      final result = await service.convert('வணக்கம் நண்பா');
      expect(result.provider, 'unchanged');
      expect(result.tamilText, 'வணக்கம் நண்பா');
      service.dispose();
    });
  });

  group('SmartReplyService', () {
    test('returns 3 local Tamil suggestions for greetings when offline',
        () async {
      final service = SmartReplyService(geminiApiKey: '');
      final replies = await service.suggestReplies(
        lastIncomingMessage: 'வணக்கம்! எப்படி இருக்கீங்க?',
        userLanguage: 'ta',
      );
      expect(replies, hasLength(3));
      expect(replies.first.provider, 'local');
      expect(replies.first.text, contains('வணக்கம்'));
      service.dispose();
    });

    test('uses Gemini JSON array replies and caches results', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': '["சரி மச்சி 👍", "இப்போ வரேன்!", "5 நிமிஷம்"]'},
                  ],
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = SmartReplyService(
        httpClient: client,
        geminiApiKey: 'test-key',
      );

      final first = await service.suggestReplies(
        lastIncomingMessage: 'Are you coming now?',
        userLanguage: 'ta',
      );
      expect(first, hasLength(3));
      expect(first.first.provider, 'gemini');
      expect(first.first.text, 'சரி மச்சி 👍');

      final second = await service.suggestReplies(
        lastIncomingMessage: 'Are you coming now?',
        userLanguage: 'ta',
      );
      expect(second, hasLength(3));
      expect(calls, 1);
      service.dispose();
    });
  });
}
