import 'dart:convert';

import 'package:drift/drift.dart';

import '../domain/models/chat_conversation.dart';
import '../domain/models/chat_message.dart';
import 'local_chat_db.dart';

/// Conversation cache and OutboxQueue operations for [LocalChatDb].
extension LocalChatOutboxAndConversations on LocalChatDb {
  Future<List<ChatConversation>> getConversations() async {
    final rows = await customSelect(
      'SELECT * FROM cached_conversations ORDER BY last_message_at DESC',
    ).get();
    return rows.map((r) => ChatConversation.fromDbRow(r.data)).toList();
  }

  Future<void> upsertConversation(ChatConversation convo) async {
    await customInsert(
      '''
      INSERT INTO cached_conversations (
        peer_id, peer_profile_id, peer_name, peer_avatar_url, peer_language,
        peer_is_online, peer_last_seen, last_message_id, last_message_text,
        last_message_type, last_message_status, last_message_sender_id,
        last_message_at, unread_count
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(peer_id) DO UPDATE SET
        peer_profile_id = excluded.peer_profile_id,
        peer_name = excluded.peer_name,
        peer_avatar_url = excluded.peer_avatar_url,
        peer_language = excluded.peer_language,
        peer_is_online = excluded.peer_is_online,
        peer_last_seen = excluded.peer_last_seen,
        last_message_id = excluded.last_message_id,
        last_message_text = excluded.last_message_text,
        last_message_type = excluded.last_message_type,
        last_message_status = excluded.last_message_status,
        last_message_sender_id = excluded.last_message_sender_id,
        last_message_at = excluded.last_message_at,
        unread_count = excluded.unread_count
      ''',
      variables: [
        Variable.withString(convo.peerId),
        Variable.withString(convo.peerProfileId),
        Variable.withString(convo.peerName),
        Variable(convo.peerAvatarUrl),
        Variable.withString(convo.peerLanguage),
        Variable.withInt(convo.peerIsOnline ? 1 : 0),
        Variable(convo.peerLastSeen?.toUtc().millisecondsSinceEpoch),
        Variable(convo.lastMessageId),
        Variable.withString(convo.lastMessageText),
        Variable.withString(convo.lastMessageType.value),
        Variable.withString(convo.lastMessageStatus.value),
        Variable(convo.lastMessageSenderId),
        Variable.withInt(convo.lastMessageAt.toUtc().millisecondsSinceEpoch),
        Variable.withInt(convo.unreadCount),
      ],
    );
  }

  Future<void> resetUnreadCount(String peerId) async {
    await customUpdate(
      'UPDATE cached_conversations SET unread_count = 0 WHERE peer_id = ?',
      variables: [Variable.withString(peerId)],
    );
  }

  Future<void> enqueueOutbox(ChatMessage msg) async {
    await customInsert(
      '''
      INSERT INTO outbox_queue (
        message_id, sender_id, receiver_id, content, type,
        media_url, local_path, metadata_json, created_at, retry_count
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0)
      ON CONFLICT(message_id) DO NOTHING
      ''',
      variables: [
        Variable.withString(msg.id),
        Variable.withString(msg.senderId),
        Variable.withString(msg.receiverId),
        Variable.withString(msg.content),
        Variable.withString(msg.type.value),
        Variable(msg.mediaUrl),
        Variable(msg.localPath),
        Variable.withString(jsonEncode(msg.metadata)),
        Variable.withInt(msg.createdAt.toUtc().millisecondsSinceEpoch),
      ],
    );
  }

  Future<List<OutboxEntry>> getOutboxItems() async {
    final rows = await customSelect(
      'SELECT * FROM outbox_queue ORDER BY created_at ASC',
    ).get();
    return rows.map((r) {
      final data = Map<String, dynamic>.from(r.data);
      data['id'] = data['message_id'];
      data['status'] = MessageStatus.sending.value;
      return OutboxEntry(
        message: ChatMessage.fromDbRow(data),
        retryCount: (data['retry_count'] as int?) ?? 0,
        lastError: data['last_error'] as String?,
      );
    }).toList();
  }

  Future<void> removeOutboxItem(String messageId) async {
    await customUpdate(
      'DELETE FROM outbox_queue WHERE message_id = ?',
      variables: [Variable.withString(messageId)],
    );
  }

  Future<void> recordOutboxRetry(String messageId, String error) async {
    await customUpdate(
      '''
      UPDATE outbox_queue
      SET retry_count = retry_count + 1, last_error = ?
      WHERE message_id = ?
      ''',
      variables: [Variable.withString(error), Variable.withString(messageId)],
    );
  }
}
