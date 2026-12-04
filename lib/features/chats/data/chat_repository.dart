import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env_config.dart';
import '../../../core/utils/uuid_v4.dart';
import '../../auth/domain/models/user_profile.dart';
import '../domain/models/chat_conversation.dart';
import '../domain/models/chat_message.dart';
import 'chat_realtime_service.dart';
import 'chat_sync_service.dart';
import 'local_chat_db.dart';
import 'media_upload_service.dart';
import 'typing_channel_service.dart';

/// Exception thrown by [ChatRepository] operations.
class ChatFailure implements Exception {
  const ChatFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Offline-first chat repository bridging Drift SQLite, Supabase Realtime,
/// read receipts, media upload, and outbox retries.
class ChatRepository {
  ChatRepository({
    required this.db,
    required this.mediaService,
    this.injectedClient,
  });

  final LocalChatDb db;
  final MediaUploadService mediaService;
  final SupabaseClient? injectedClient;

  LocalChatDb get _db => db;
  MediaUploadService get _mediaService => mediaService;

  SupabaseClient? get _client {
    if (injectedClient != null) return injectedClient;
    if (!EnvConfig.isSupabaseConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  String newMessageId() => generateUuidV4();

  Future<List<ChatConversation>> loadLocalConversations() =>
      _db.getConversations();

  Future<List<ChatMessage>> loadLocalMessages(String userId, String peerId) =>
      _db.getMessagesForPair(userId, peerId);

  RealtimeChannel? subscribeToUserMessages({
    required String currentUserId,
    required void Function(ChatMessage message) onUpsert,
    required void Function(String messageId) onDelete,
  }) {
    final client = _client;
    if (client == null) return null;
    return ChatRealtimeService.subscribeToUserMessages(
      client: client,
      db: _db,
      currentUserId: currentUserId,
      onUpsert: onUpsert,
      onDelete: onDelete,
    );
  }

  Future<void> removeChannel(RealtimeChannel? channel) async {
    final client = _client;
    if (client == null || channel == null) return;
    await client.removeChannel(channel);
  }

  TypingSession? startTypingSession({
    required String currentUserId,
    required String peerId,
    required void Function(bool isTyping) onPeerTypingChanged,
  }) {
    final client = _client;
    if (client == null) return null;
    return TypingChannelService.startSession(
      client: client,
      currentUserId: currentUserId,
      peerId: peerId,
      onPeerTypingChanged: onPeerTypingChanged,
    );
  }

  /// Sends a message optimistically (`sending` -> local DB + outbox -> Supabase `sent`).
  Future<ChatMessage> sendMessage({
    required ChatMessage optimisticMessage,
    Uint8List? mediaBytes,
    bool isPreviewMode = false,
  }) async {
    await _db.upsertMessage(optimisticMessage);
    if (isPreviewMode || _client == null) {
      final sent = optimisticMessage.copyWith(status: MessageStatus.sent);
      await _db.upsertMessage(sent);
      return sent;
    }

    await _db.enqueueOutbox(optimisticMessage);
    return _deliverSingleMessage(optimisticMessage, mediaBytes: mediaBytes);
  }

  Future<ChatMessage> _deliverSingleMessage(
    ChatMessage message, {
    Uint8List? mediaBytes,
  }) async {
    final client = _client;
    if (client == null) return message;

    try {
      var prepared = message;
      if (prepared.mediaUrl == null &&
          (mediaBytes != null || prepared.localPath != null)) {
        final bytes =
            mediaBytes ?? await File(prepared.localPath!).readAsBytes();
        final uploadedUrl = await _uploadMediaByType(
          userId: prepared.senderId,
          type: prepared.type,
          bytes: bytes,
          fileName: prepared.fileName ?? 'attachment.bin',
        );
        prepared = prepared.copyWith(mediaUrl: uploadedUrl);
        await _db.updateMessageMediaAndStatus(
          messageId: prepared.id,
          mediaUrl: uploadedUrl,
          status: MessageStatus.sending,
        );
      }

      await client.from('messages').upsert(
            prepared.toSupabaseInsert(overrideStatus: MessageStatus.sent),
            onConflict: 'id',
          );

      final sent = prepared.copyWith(status: MessageStatus.sent);
      await _db.updateMessageStatus(sent.id, MessageStatus.sent);
      await _db.removeOutboxItem(sent.id);
      return sent;
    } catch (error) {
      await _db.recordOutboxRetry(message.id, error.toString());
      return message;
    }
  }

  Future<String> _uploadMediaByType({
    required String userId,
    required MessageType type,
    required Uint8List bytes,
    required String fileName,
  }) {
    switch (type) {
      case MessageType.image:
        return _mediaService.uploadImage(userId: userId, bytes: bytes);
      case MessageType.audio:
        return _mediaService.uploadAudio(userId: userId, bytes: bytes);
      case MessageType.file:
      case MessageType.text:
      case MessageType.location:
      case MessageType.contact:
      case MessageType.system:
        return _mediaService.uploadFile(
          userId: userId,
          bytes: bytes,
          fileName: fileName,
        );
    }
  }

  Future<int> flushOutbox(String currentUserId) async {
    if (_client == null) return 0;
    final pending = await _db.getOutboxItems();
    var flushedCount = 0;
    for (final entry in pending) {
      if (entry.message.senderId != currentUserId) continue;
      final result = await _deliverSingleMessage(entry.message);
      if (result.status == MessageStatus.sent) flushedCount++;
    }
    return flushedCount;
  }

  Future<void> markMessagesAsDelivered({
    required String currentUserId,
    required String senderId,
  }) =>
      ChatSyncService.markMessagesAsDelivered(
        client: _client,
        db: _db,
        currentUserId: currentUserId,
        senderId: senderId,
      );

  Future<void> markMessagesAsRead({
    required String currentUserId,
    required String peerId,
  }) =>
      ChatSyncService.markMessagesAsRead(
        client: _client,
        db: _db,
        currentUserId: currentUserId,
        peerId: peerId,
      );

  Future<ChatMessage> toggleReaction({
    required ChatMessage message,
    required String currentUserId,
    required String emoji,
    bool isPreviewMode = false,
  }) async {
    final nextMeta = ChatRealtimeService.buildUpdatedReactionMetadata(
      message: message,
      currentUserId: currentUserId,
      emoji: emoji,
    );
    final updated = message.copyWith(metadata: nextMeta);
    await _db.updateMessageMetadata(message.id, nextMeta);

    final client = _client;
    if (!isPreviewMode && client != null) {
      await client
          .from('messages')
          .update({'metadata': nextMeta})
          .eq('id', message.id);
    }
    return updated;
  }

  Future<void> deleteForMe(String messageId) => _db.markDeletedForMe(messageId);

  Future<void> deleteForEveryone({
    required ChatMessage message,
    required String currentUserId,
    bool isPreviewMode = false,
  }) async {
    if (message.senderId != currentUserId) {
      throw const ChatFailure(
        'Only the sender can delete this message for everyone.',
      );
    }
    final client = _client;
    if (!isPreviewMode && client != null) {
      await client
          .from('messages')
          .delete()
          .eq('id', message.id)
          .eq('sender_id', currentUserId);
    }
    await _db.removeOutboxItem(message.id);
    await _db.deleteMessageHard(message.id);
  }

  Future<List<ChatMessage>> syncRoomMessages(
    String currentUserId,
    String peerId,
  ) =>
      ChatSyncService.syncRoomMessages(
        client: _client,
        db: _db,
        currentUserId: currentUserId,
        peerId: peerId,
      );

  Future<List<ChatConversation>> syncConversations(
    String currentUserId,
    List<UserProfile> friends,
  ) =>
      ChatSyncService.syncConversations(
        client: _client,
        db: _db,
        currentUserId: currentUserId,
        friends: friends,
      );
}

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(
    db: ref.watch(localChatDbProvider),
    mediaService: ref.watch(mediaUploadServiceProvider),
  );
});
