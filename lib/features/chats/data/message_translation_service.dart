import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../translation/data/free_translation_engine.dart';
import '../../translation/domain/language_locale_mapper.dart';
import '../../translation/domain/translation_result.dart';
import '../domain/models/chat_message.dart';
import 'local_chat_db.dart';

/// Translates incoming text & voice-note transcripts into the current user's
/// preferred language and caches results in local Drift DB + message metadata.
class MessageTranslationService {
  const MessageTranslationService({
    required this.engine,
    required this.db,
  });

  final FreeTranslationEngine engine;
  final LocalChatDb db;

  FreeTranslationEngine get _engine => engine;
  LocalChatDb get _db => db;

  Future<ChatMessage> translateAndCache({
    required ChatMessage message,
    required String targetLang,
    String? hintSourceLang,
    bool forceGemini = false,
  }) async {
    if (message.type != MessageType.text && message.type != MessageType.audio) {
      return message;
    }
    final sourceText = message.translatableSourceText.trim();
    if (sourceText.isEmpty) return message;

    final normalizedTarget = normalizeLanguageCode(targetLang);
    if (!forceGemini &&
        message.targetLang == normalizedTarget &&
        message.translatedText != null) {
      return message;
    }

    final result = await _engine.translate(
      text: sourceText,
      sourceLang: hintSourceLang ?? message.sourceLang ?? 'auto',
      targetLang: normalizedTarget,
      forceGemini: forceGemini,
    );

    if (result.provider == TranslationProvider.fallback) {
      return message;
    }

    final nextMeta = Map<String, dynamic>.from(message.metadata)
      ..['translated_text'] = result.translatedText
      ..['source_lang'] = result.sourceLang
      ..['target_lang'] = result.targetLang
      ..['translation_provider'] = result.provider.value;

    await _db.updateMessageMetadata(message.id, nextMeta);
    return message.copyWith(metadata: nextMeta);
  }
}

final messageTranslationServiceProvider = Provider<MessageTranslationService>(
  (ref) => MessageTranslationService(
    engine: ref.watch(freeTranslationEngineProvider),
    db: ref.watch(localChatDbProvider),
  ),
);
