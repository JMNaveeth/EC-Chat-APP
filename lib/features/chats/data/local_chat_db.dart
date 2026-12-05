import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/models/chat_message.dart';
import 'local_chat_schema.dart';

export 'local_chat_db_extensions.dart';

/// Outbox queue entry for offline-first message delivery & retry.
class OutboxEntry {
  const OutboxEntry({
    required this.message,
    required this.retryCount,
    this.lastError,
  });

  final ChatMessage message;
  final int retryCount;
  final String? lastError;
}

/// Offline-first Drift SQLite database caching Messages, Conversations, and OutboxQueue.
class LocalChatDb extends GeneratedDatabase {
  LocalChatDb(super.e);

  factory LocalChatDb.open() {
    if (kIsWeb) return LocalChatDb(NativeDatabase.memory());
    return LocalChatDb(
      LazyDatabase(() async {
        final dir = await getApplicationDocumentsDirectory();
        final file = File(p.join(dir.path, 'ec_chat_v2.sqlite'));
        return NativeDatabase.createInBackground(file);
      }),
    );
  }

  factory LocalChatDb.inMemory() => LocalChatDb(NativeDatabase.memory());

  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (_) => createLocalChatSchema(this),
        onUpgrade: (_, _, _) => createLocalChatSchema(this),
      );

  Future<List<ChatMessage>> getMessagesForPair(
    String userA,
    String userB, {
    int limit = 150,
  }) async {
    final rows = await customSelect(
      '''
      SELECT * FROM (
        SELECT * FROM cached_messages
        WHERE deleted_for_me = 0
          AND ((sender_id = ? AND receiver_id = ?)
            OR (sender_id = ? AND receiver_id = ?))
        ORDER BY created_at DESC
        LIMIT ?
      ) ORDER BY created_at ASC
      ''',
      variables: [
        Variable.withString(userA),
        Variable.withString(userB),
        Variable.withString(userB),
        Variable.withString(userA),
        Variable.withInt(limit),
      ],
    ).get();
    return rows.map((r) => ChatMessage.fromDbRow(r.data)).toList();
  }

  Future<void> upsertMessage(ChatMessage msg) async {
    final existing = await customSelect(
      'SELECT status, local_path, deleted_for_me FROM cached_messages WHERE id = ?',
      variables: [Variable.withString(msg.id)],
    ).getSingleOrNull();

    final mergedStatus = existing == null
        ? msg.status
        : MessageStatus.preserveHighest(
            MessageStatus.fromString(existing.data['status'] as String?),
            msg.status,
          );
    final mergedLocalPath =
        msg.localPath ?? existing?.data['local_path'] as String?;
    final deletedFlag =
        msg.deletedForMe || ((existing?.data['deleted_for_me'] as int?) ?? 0) == 1;

    await customInsert(
      '''
      INSERT INTO cached_messages (
        id, sender_id, receiver_id, content, type, status,
        media_url, local_path, metadata_json, created_at, deleted_for_me
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        content = excluded.content,
        type = excluded.type,
        status = excluded.status,
        media_url = COALESCE(excluded.media_url, cached_messages.media_url),
        local_path = COALESCE(excluded.local_path, cached_messages.local_path),
        metadata_json = excluded.metadata_json,
        deleted_for_me = excluded.deleted_for_me
      ''',
      variables: [
        Variable.withString(msg.id),
        Variable.withString(msg.senderId),
        Variable.withString(msg.receiverId),
        Variable.withString(msg.content),
        Variable.withString(msg.type.value),
        Variable.withString(mergedStatus.value),
        Variable(msg.mediaUrl),
        Variable(mergedLocalPath),
        Variable.withString(jsonEncode(msg.metadata)),
        Variable.withInt(msg.createdAt.toUtc().millisecondsSinceEpoch),
        Variable.withInt(deletedFlag ? 1 : 0),
      ],
    );
  }

  Future<void> upsertMessages(List<ChatMessage> messages) async {
    if (messages.isEmpty) return;
    await transaction(() async {
      for (final msg in messages) {
        await upsertMessage(msg);
      }
    });
  }

  Future<void> updateMessageStatus(String messageId, MessageStatus status) async {
    final existing = await customSelect(
      'SELECT status FROM cached_messages WHERE id = ?',
      variables: [Variable.withString(messageId)],
    ).getSingleOrNull();
    if (existing == null) return;
    final current = MessageStatus.fromString(existing.data['status'] as String?);
    final merged = MessageStatus.preserveHighest(current, status);
    await customUpdate(
      'UPDATE cached_messages SET status = ? WHERE id = ?',
      variables: [Variable.withString(merged.value), Variable.withString(messageId)],
    );
  }

  Future<void> updateMessageMediaAndStatus({
    required String messageId,
    required String mediaUrl,
    required MessageStatus status,
  }) async {
    await customUpdate(
      'UPDATE cached_messages SET media_url = ?, status = ? WHERE id = ?',
      variables: [
        Variable.withString(mediaUrl),
        Variable.withString(status.value),
        Variable.withString(messageId),
      ],
    );
  }

  Future<void> updateMessageMetadata(
    String messageId,
    Map<String, dynamic> metadata,
  ) async {
    await customUpdate(
      'UPDATE cached_messages SET metadata_json = ? WHERE id = ?',
      variables: [
        Variable.withString(jsonEncode(metadata)),
        Variable.withString(messageId),
      ],
    );
  }

  Future<void> markMessagesStatusForSender({
    required String senderId,
    required String receiverId,
    required MessageStatus newStatus,
  }) async {
    final allowedPrevious = newStatus == MessageStatus.read
        ? "('sent', 'delivered')"
        : "('sent')";
    await customUpdate(
      '''
      UPDATE cached_messages
      SET status = ?
      WHERE sender_id = ? AND receiver_id = ? AND status IN $allowedPrevious
      ''',
      variables: [
        Variable.withString(newStatus.value),
        Variable.withString(senderId),
        Variable.withString(receiverId),
      ],
    );
  }

  Future<void> markDeletedForMe(String messageId) async {
    await customUpdate(
      'UPDATE cached_messages SET deleted_for_me = 1 WHERE id = ?',
      variables: [Variable.withString(messageId)],
    );
  }

  Future<void> deleteMessageHard(String messageId) async {
    await customUpdate(
      'DELETE FROM cached_messages WHERE id = ?',
      variables: [Variable.withString(messageId)],
    );
  }
}

final localChatDbProvider = Provider<LocalChatDb>((ref) {
  final db = LocalChatDb.open();
  ref.onDispose(db.close);
  return db;
});
