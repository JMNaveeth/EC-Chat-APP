import 'dart:convert';

import 'package:drift/drift.dart';

import '../../chats/data/local_chat_db.dart';
import '../domain/models/group_models.dart';

/// Offline SQLite persistence for multilingual [ChatGroup] and [GroupMessage].
extension LocalGroupDbExtensions on LocalChatDb {
  Future<List<ChatGroup>> getGroups() async {
    final rows = await customSelect(
      'SELECT * FROM cached_groups ORDER BY last_message_at DESC',
    ).get();
    return rows.map((r) => ChatGroup.fromDbRow(r.data)).toList();
  }

  Future<void> upsertGroup(ChatGroup group) async {
    final membersJson = jsonEncode(
      group.members.map((m) => m.toJson()).toList(),
    );
    await customInsert(
      '''
      INSERT INTO cached_groups (
        id, name, description, avatar_url, created_by, members_json,
        last_message_text, last_message_sender_name, last_message_at, unread_count
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        name = excluded.name,
        description = excluded.description,
        avatar_url = excluded.avatar_url,
        members_json = excluded.members_json,
        last_message_text = excluded.last_message_text,
        last_message_sender_name = excluded.last_message_sender_name,
        last_message_at = excluded.last_message_at,
        unread_count = excluded.unread_count
      ''',
      variables: [
        Variable.withString(group.id),
        Variable.withString(group.name),
        Variable.withString(group.description),
        Variable(group.avatarUrl),
        Variable.withString(group.createdBy),
        Variable.withString(membersJson),
        Variable.withString(group.lastMessageText),
        Variable(group.lastMessageSenderName),
        Variable.withInt(group.lastMessageAt.toUtc().millisecondsSinceEpoch),
        Variable.withInt(group.unreadCount),
      ],
    );
  }

  Future<void> upsertGroups(List<ChatGroup> groups) async {
    if (groups.isEmpty) return;
    await transaction(() async {
      for (final group in groups) {
        await upsertGroup(group);
      }
    });
  }

  Future<List<GroupMessage>> getGroupMessages(
    String groupId, {
    int limit = 150,
  }) async {
    final rows = await customSelect(
      '''
      SELECT * FROM (
        SELECT * FROM cached_group_messages
        WHERE group_id = ?
        ORDER BY created_at DESC
        LIMIT ?
      ) ORDER BY created_at ASC
      ''',
      variables: [
        Variable.withString(groupId),
        Variable.withInt(limit),
      ],
    ).get();
    return rows.map((r) => GroupMessage.fromDbRow(r.data)).toList();
  }

  Future<void> upsertGroupMessage(GroupMessage msg) async {
    final existing = await customSelect(
      'SELECT metadata_json FROM cached_group_messages WHERE id = ?',
      variables: [Variable.withString(msg.id)],
    ).getSingleOrNull();

    var mergedMeta = Map<String, dynamic>.from(msg.metadata);
    if (existing != null) {
      final raw = existing.data['metadata_json'] as String?;
      if (raw != null && raw.isNotEmpty) {
        try {
          final prev = jsonDecode(raw);
          if (prev is Map) {
            final prevMap = Map<String, dynamic>.from(prev);
            mergedMeta = {...prevMap, ...mergedMeta};
          }
        } catch (_) {}
      }
    }

    await customInsert(
      '''
      INSERT INTO cached_group_messages (
        id, group_id, sender_id, sender_name, sender_language,
        content, type, media_url, metadata_json, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        sender_name = excluded.sender_name,
        sender_language = excluded.sender_language,
        content = excluded.content,
        type = excluded.type,
        media_url = COALESCE(excluded.media_url, cached_group_messages.media_url),
        metadata_json = excluded.metadata_json
      ''',
      variables: [
        Variable.withString(msg.id),
        Variable.withString(msg.groupId),
        Variable.withString(msg.senderId),
        Variable.withString(msg.senderName),
        Variable.withString(msg.senderLanguage),
        Variable.withString(msg.content),
        Variable.withString(msg.type.value),
        Variable(msg.mediaUrl),
        Variable.withString(jsonEncode(mergedMeta)),
        Variable.withInt(msg.createdAt.toUtc().millisecondsSinceEpoch),
      ],
    );
  }

  Future<void> upsertGroupMessages(List<GroupMessage> messages) async {
    if (messages.isEmpty) return;
    await transaction(() async {
      for (final msg in messages) {
        await upsertGroupMessage(msg);
      }
    });
  }

  Future<void> updateGroupMessageMetadata(
    String messageId,
    Map<String, dynamic> metadata,
  ) async {
    await customUpdate(
      'UPDATE cached_group_messages SET metadata_json = ? WHERE id = ?',
      variables: [
        Variable.withString(jsonEncode(metadata)),
        Variable.withString(messageId),
      ],
    );
  }

  Future<void> resetGroupUnread(String groupId) async {
    await customUpdate(
      'UPDATE cached_groups SET unread_count = 0 WHERE id = ?',
      variables: [Variable.withString(groupId)],
    );
  }
}
