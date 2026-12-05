import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env_config.dart';
import '../../../core/utils/uuid_v4.dart';
import '../../auth/domain/models/user_profile.dart';
import '../../chats/data/local_chat_db.dart';
import '../../chats/domain/models/chat_message.dart';
import '../../translation/data/free_translation_engine.dart';
import '../../translation/domain/language_locale_mapper.dart';
import '../../translation/domain/translation_result.dart';
import '../domain/models/group_models.dart';
import 'group_sync_service.dart';
import 'local_group_db_extensions.dart';

/// Offline-first Group Chat repository with batched Supabase queries,
/// filtered Realtime message streams, and automatic translation caching.
class GroupRepository {
  GroupRepository({
    required this.db,
    required this.translator,
    this.injectedClient,
  });

  final LocalChatDb db;
  final FreeTranslationEngine translator;
  final SupabaseClient? injectedClient;

  SupabaseClient? get _client {
    if (injectedClient != null) return injectedClient;
    if (!EnvConfig.isSupabaseConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<List<ChatGroup>> loadLocalGroups() => db.getGroups();

  Future<List<GroupMessage>> loadLocalGroupMessages(String groupId) =>
      db.getGroupMessages(groupId);

  Future<List<ChatGroup>> fetchGroups(String currentUserId) async {
    final client = _client;
    if (client == null) return db.getGroups();

    final groups = await fetchGroupsRemote(client, currentUserId);
    await db.upsertGroups(groups);
    return groups;
  }

  Future<ChatGroup> createGroup({
    required String name,
    String description = '',
    required UserProfile creator,
    required List<UserProfile> selectedFriends,
  }) async {
    final now = DateTime.now().toUtc();
    final groupId = generateUuidV4();
    final members = [
      GroupMember(
        userId: creator.id,
        displayName: creator.name,
        preferredLanguage: creator.preferredLanguage,
        avatarUrl: creator.profileImageUrl,
        role: 'admin',
      ),
      for (final f in selectedFriends)
        GroupMember(
          userId: f.id,
          displayName: f.name,
          preferredLanguage: f.preferredLanguage,
          avatarUrl: f.profileImageUrl,
        ),
    ];

    final group = ChatGroup(
      id: groupId,
      name: name.trim(),
      description: description.trim(),
      createdBy: creator.id,
      members: members,
      lastMessageText: '${creator.name} created group "${name.trim()}"',
      lastMessageSenderName: creator.name,
      lastMessageAt: now,
    );

    final client = _client;
    if (client != null) {
      await client.from('groups').insert({
        'id': groupId,
        'name': group.name,
        'description': group.description,
        'created_by': creator.id,
      });
      await client.from('group_members').insert([
        for (final m in members)
          {
            'group_id': groupId,
            'user_id': m.userId,
            'role': m.role,
          },
      ]);
      await client.from('group_messages').insert({
        'id': generateUuidV4(),
        'group_id': groupId,
        'sender_id': creator.id,
        'content': group.lastMessageText,
        'type': MessageType.system.value,
        'metadata': {
          'sender_name': creator.name,
          'sender_lang': creator.preferredLanguage,
        },
      });
    }

    await db.upsertGroup(group);
    return group;
  }

  Future<List<GroupMessage>> fetchGroupMessages(
    String groupId, {
    Map<String, GroupMember> memberMap = const {},
  }) async {
    final client = _client;
    if (client == null) return db.getGroupMessages(groupId);

    final rows = await client
        .from('group_messages')
        .select()
        .eq('group_id', groupId)
        .order('created_at', ascending: true)
        .limit(150);

    final messages = (rows as List).map((raw) {
      final row = Map<String, dynamic>.from(raw as Map);
      final member = memberMap[row['sender_id'] as String];
      return GroupMessage.fromSupabase(
        row,
        senderName: member?.displayName,
        senderLanguage: member?.preferredLanguage,
      );
    }).toList();

    await db.upsertGroupMessages(messages);
    return db.getGroupMessages(groupId);
  }

  RealtimeChannel? subscribeToGroupMessages({
    required String groupId,
    required void Function(Map<String, dynamic> row) onInsertOrUpdate,
  }) {
    final client = _client;
    if (client == null) return null;

    final channel = client.channel('group_messages:$groupId');
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'group_messages',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'group_id',
        value: groupId,
      ),
      callback: (payload) {
        if (payload.newRecord.isNotEmpty) {
          onInsertOrUpdate(Map<String, dynamic>.from(payload.newRecord));
        }
      },
    );
    channel.subscribe();
    return channel;
  }

  Future<void> removeChannel(RealtimeChannel? channel) async {
    final client = _client;
    if (client != null && channel != null) {
      await client.removeChannel(channel);
    }
  }

  Future<GroupMessage> sendGroupMessage({
    required String groupId,
    required String senderId,
    required String senderName,
    required String senderLanguage,
    required String content,
    MessageType type = MessageType.text,
    String? mediaUrl,
    Map<String, dynamic> extraMetadata = const {},
  }) async {
    final msg = GroupMessage(
      id: generateUuidV4(),
      groupId: groupId,
      senderId: senderId,
      senderName: senderName,
      senderLanguage: normalizeLanguageCode(senderLanguage),
      content: content,
      type: type,
      mediaUrl: mediaUrl,
      metadata: {
        'sender_name': senderName,
        'sender_lang': normalizeLanguageCode(senderLanguage),
        ...extraMetadata,
      },
      createdAt: DateTime.now().toUtc(),
    );

    await db.upsertGroupMessage(msg);
    final client = _client;
    if (client != null) {
      await client.from('group_messages').insert({
        'id': msg.id,
        'group_id': msg.groupId,
        'sender_id': msg.senderId,
        'content': msg.content,
        'type': msg.type.value,
        'media_url': msg.mediaUrl,
        'metadata': msg.metadata,
      });
    }
    return msg;
  }

  Future<GroupMessage> translateGroupMessage({
    required GroupMessage message,
    required String targetLang,
    bool forceGemini = false,
  }) async {
    if (message.type != MessageType.text && message.type != MessageType.audio) {
      return message;
    }
    final text = message.content.trim();
    if (text.isEmpty) return message;

    final target = normalizeLanguageCode(targetLang);
    if (!forceGemini &&
        message.targetLang == target &&
        message.translatedText != null) {
      return message;
    }

    final result = await translator.translate(
      text: text,
      sourceLang: message.senderLanguage,
      targetLang: target,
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

    await db.updateGroupMessageMetadata(message.id, nextMeta);
    return message.copyWith(metadata: nextMeta);
  }
}

final groupRepositoryProvider = Provider<GroupRepository>((ref) {
  return GroupRepository(
    db: ref.read(localChatDbProvider),
    translator: ref.read(freeTranslationEngineProvider),
  );
});
