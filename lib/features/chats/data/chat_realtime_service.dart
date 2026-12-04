import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/models/chat_message.dart';
import 'local_chat_db.dart';

/// Filtered Supabase Realtime subscription & reaction metadata helpers.
class ChatRealtimeService {
  const ChatRealtimeService._();

  /// Subscribes to `messages` filtered strictly by `receiver_id` and `sender_id`.
  static RealtimeChannel subscribeToUserMessages({
    required SupabaseClient client,
    required LocalChatDb db,
    required String currentUserId,
    required void Function(ChatMessage message) onUpsert,
    required void Function(String messageId) onDelete,
  }) {
    void handlePayload(PostgresChangePayload payload) async {
      if (payload.eventType == PostgresChangeEvent.delete) {
        final oldId = payload.oldRecord['id'] as String?;
        if (oldId != null && oldId.isNotEmpty) {
          await db.deleteMessageHard(oldId);
          onDelete(oldId);
        }
        return;
      }
      if (payload.newRecord.isEmpty) return;
      final incoming = ChatMessage.fromSupabase(payload.newRecord);
      await db.upsertMessage(incoming);
      onUpsert(incoming);
    }

    return client
        .channel('messages:$currentUserId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'receiver_id',
            value: currentUserId,
          ),
          callback: handlePayload,
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'sender_id',
            value: currentUserId,
          ),
          callback: handlePayload,
        )
        .subscribe();
  }

  /// Toggles an emoji reaction for [currentUserId] inside message metadata.
  static Map<String, dynamic> buildUpdatedReactionMetadata({
    required ChatMessage message,
    required String currentUserId,
    required String emoji,
  }) {
    final nextMeta = Map<String, dynamic>.from(message.metadata);
    final reactionsMap = <String, List<String>>{
      for (final entry in message.reactions.entries)
        entry.key: List<String>.from(entry.value),
    };
    final users = reactionsMap[emoji] ?? <String>[];
    if (users.contains(currentUserId)) {
      users.remove(currentUserId);
      if (users.isEmpty) {
        reactionsMap.remove(emoji);
      } else {
        reactionsMap[emoji] = users;
      }
    } else {
      users.add(currentUserId);
      reactionsMap[emoji] = users;
    }
    nextMeta['reactions'] = reactionsMap;
    return nextMeta;
  }
}
