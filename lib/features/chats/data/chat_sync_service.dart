import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/domain/models/user_profile.dart';
import '../domain/models/chat_conversation.dart';
import '../domain/models/chat_message.dart';
import 'local_chat_db.dart';

/// Handles room/conversation sync & read/delivery receipt updates.
class ChatSyncService {
  const ChatSyncService._();

  static Future<void> markMessagesAsDelivered({
    required SupabaseClient? client,
    required LocalChatDb db,
    required String currentUserId,
    required String senderId,
  }) async {
    await db.markMessagesStatusForSender(
      senderId: senderId,
      receiverId: currentUserId,
      newStatus: MessageStatus.delivered,
    );
    if (client == null) return;
    try {
      await client
          .from('messages')
          .update({'status': MessageStatus.delivered.value})
          .eq('sender_id', senderId)
          .eq('receiver_id', currentUserId)
          .eq('status', MessageStatus.sent.value);
    } catch (_) {}
  }

  static Future<void> markMessagesAsRead({
    required SupabaseClient? client,
    required LocalChatDb db,
    required String currentUserId,
    required String peerId,
  }) async {
    await db.markMessagesStatusForSender(
      senderId: peerId,
      receiverId: currentUserId,
      newStatus: MessageStatus.read,
    );
    await db.resetUnreadCount(peerId);
    if (client == null) return;
    try {
      await client
          .from('messages')
          .update({'status': MessageStatus.read.value})
          .eq('sender_id', peerId)
          .eq('receiver_id', currentUserId)
          .inFilter('status', [
        MessageStatus.sent.value,
        MessageStatus.delivered.value,
      ]);
    } catch (_) {}
  }

  static Future<List<ChatMessage>> syncRoomMessages({
    required SupabaseClient? client,
    required LocalChatDb db,
    required String currentUserId,
    required String peerId,
  }) async {
    if (client != null) {
      final rows = await client
          .from('messages')
          .select()
          .or(
            'and(sender_id.eq.$currentUserId,receiver_id.eq.$peerId),'
            'and(sender_id.eq.$peerId,receiver_id.eq.$currentUserId)',
          )
          .order('created_at', ascending: false)
          .limit(150);
      await db.upsertMessages(rows.map(ChatMessage.fromSupabase).toList());
    }
    return db.getMessagesForPair(currentUserId, peerId);
  }

  static Future<List<ChatConversation>> syncConversations({
    required SupabaseClient? client,
    required LocalChatDb db,
    required String currentUserId,
    required List<UserProfile> friends,
  }) async {
    if (client == null) return db.getConversations();

    final rows = await client
        .from('messages')
        .select()
        .or('sender_id.eq.$currentUserId,receiver_id.eq.$currentUserId')
        .order('created_at', ascending: false)
        .limit(300);

    final messages = rows.map(ChatMessage.fromSupabase).toList();
    await db.upsertMessages(messages);

    final latestByPeer = <String, ChatMessage>{};
    final unreadByPeer = <String, int>{};
    for (final msg in messages) {
      final peerId =
          msg.senderId == currentUserId ? msg.receiverId : msg.senderId;
      latestByPeer.putIfAbsent(peerId, () => msg);
      if (msg.receiverId == currentUserId &&
          msg.status != MessageStatus.read) {
        unreadByPeer[peerId] = (unreadByPeer[peerId] ?? 0) + 1;
      }
    }

    for (final friend in friends) {
      final lastMsg = latestByPeer[friend.id];
      await db.upsertConversation(
        ChatConversation(
          peerId: friend.id,
          peerProfileId: friend.profileId,
          peerName: friend.name.isEmpty ? friend.profileId : friend.name,
          peerAvatarUrl: friend.profileImageUrl,
          peerLanguage: friend.preferredLanguage,
          peerIsOnline: friend.isOnline,
          peerLastSeen: friend.lastSeen,
          lastMessageId: lastMsg?.id,
          lastMessageText: lastMsg?.previewText ?? 'Tap to start chatting',
          lastMessageType: lastMsg?.type ?? MessageType.system,
          lastMessageStatus: lastMsg?.status ?? MessageStatus.sent,
          lastMessageSenderId: lastMsg?.senderId,
          lastMessageAt:
              lastMsg?.createdAt ?? friend.lastSeen ?? DateTime.now().toUtc(),
          unreadCount: unreadByPeer[friend.id] ?? 0,
        ),
      );
    }

    return db.getConversations();
  }
}
