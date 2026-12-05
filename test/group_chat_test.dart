import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:ec_chat/features/chats/data/local_chat_db.dart';
import 'package:ec_chat/features/chats/domain/models/chat_message.dart';
import 'package:ec_chat/features/groups/data/group_repository.dart';
import 'package:ec_chat/features/groups/data/local_group_db_extensions.dart';
import 'package:ec_chat/features/groups/domain/models/group_models.dart';
import 'package:ec_chat/features/translation/data/free_translation_engine.dart';

void main() {
  group('GroupModels & LocalGroupDbExtensions', () {
    test('persists and restores ChatGroup and GroupMessage in Drift v3',
        () async {
      final db = LocalChatDb.inMemory();
      addTearDown(db.close);

      final now = DateTime.now().toUtc();
      final group = ChatGroup(
        id: 'grp-1',
        name: 'Global Friends',
        description: 'Multi-language group',
        createdBy: 'u1',
        members: const [
          GroupMember(
            userId: 'u1',
            displayName: 'Naveeth',
            preferredLanguage: 'ta',
            role: 'admin',
          ),
          GroupMember(
            userId: 'u2',
            displayName: 'Aiko',
            preferredLanguage: 'ja',
          ),
        ],
        lastMessageText: 'こんにちは！',
        lastMessageSenderName: 'Aiko',
        lastMessageAt: now,
        unreadCount: 2,
      );

      expect(group.uniqueLanguages, ['ta', 'ja']);
      await db.upsertGroup(group);

      final loadedGroups = await db.getGroups();
      expect(loadedGroups, hasLength(1));
      expect(loadedGroups.first.name, 'Global Friends');
      expect(loadedGroups.first.members, hasLength(2));
      expect(loadedGroups.first.unreadCount, 2);

      await db.resetGroupUnread('grp-1');
      final afterReset = await db.getGroups();
      expect(afterReset.first.unreadCount, 0);

      final msg = GroupMessage(
        id: 'gm-1',
        groupId: 'grp-1',
        senderId: 'u2',
        senderName: 'Aiko',
        senderLanguage: 'ja',
        content: 'こんにちは！',
        type: MessageType.text,
        createdAt: now,
      );
      await db.upsertGroupMessage(msg);

      final loadedMsgs = await db.getGroupMessages('grp-1');
      expect(loadedMsgs, hasLength(1));
      expect(loadedMsgs.first.senderLanguage, 'ja');
      expect(loadedMsgs.first.content, 'こんにちは！');
    });

    test('GroupRepository.translateGroupMessage caches translated metadata',
        () async {
      final db = LocalChatDb.inMemory();
      addTearDown(db.close);

      final client = MockClient((request) async {
        expect(request.url.host, 'translate.googleapis.com');
        return http.Response(
          jsonEncode([
            [
              ['வணக்கம் நண்பர்களே!', 'こんにちは友達！'],
            ],
            null,
            'ja',
          ]),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final engine = FreeTranslationEngine(httpClient: client, geminiApiKey: '');
      addTearDown(engine.dispose);
      final repo = GroupRepository(db: db, translator: engine);

      final incoming = GroupMessage(
        id: 'gm-2',
        groupId: 'grp-1',
        senderId: 'u2',
        senderName: 'Aiko',
        senderLanguage: 'ja',
        content: 'こんにちは友達！',
        type: MessageType.text,
        createdAt: DateTime.now().toUtc(),
      );
      await db.upsertGroupMessage(incoming);

      final translated = await repo.translateGroupMessage(
        message: incoming,
        targetLang: 'ta',
      );
      expect(translated.hasTranslation, isTrue);
      expect(translated.translatedText, 'வணக்கம் நண்பர்களே!');
      expect(translated.sourceLang, 'ja');
      expect(translated.targetLang, 'ta');

      final cached = await db.getGroupMessages('grp-1');
      expect(cached.first.translatedText, 'வணக்கம் நண்பர்களே!');
    });
  });
}
