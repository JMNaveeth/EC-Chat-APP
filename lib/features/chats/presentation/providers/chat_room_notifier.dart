import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../data/chat_repository.dart';
import '../../data/typing_channel_service.dart';
import '../../domain/models/chat_message.dart';
import 'chat_list_notifier.dart';
import 'chat_room_state.dart';

export 'chat_room_state.dart';

/// Family notifier managing local-first messages, realtime updates, typing
/// broadcasts, media uploads, replies, reactions, and deletions for [peerId].
class ChatRoomNotifier extends Notifier<ChatRoomState> {
  ChatRoomNotifier(this.peerId);

  final String peerId;
  RealtimeChannel? _channel;
  TypingSession? _typingSession;

  ChatRepository get _repo => ref.read(chatRepositoryProvider);

  @override
  ChatRoomState build() {
    final repo = ref.read(chatRepositoryProvider);
    final auth = ref.watch(authNotifierProvider);
    final userId = auth.profile?.id;

    ref.onDispose(() {
      final channel = _channel;
      final typing = _typingSession;
      _channel = null;
      _typingSession = null;
      if (channel != null) {
        unawaited(repo.removeChannel(channel));
      }
      if (typing != null) {
        unawaited(typing.dispose());
      }
    });

    if (userId == null) return const ChatRoomState();

    Future.microtask(() => _init(userId, auth.isPreviewMode));
    return const ChatRoomState(isLoading: true);
  }

  Future<void> _init(String userId, bool isPreviewMode) async {
    final local = await _repo.loadLocalMessages(userId, peerId);
    if (local.isNotEmpty) {
      state = state.copyWith(messages: local, isLoading: false);
    } else if (isPreviewMode) {
      state = state.copyWith(
        messages: _previewMessages(userId),
        isLoading: false,
      );
      return;
    }

    if (isPreviewMode) {
      state = state.copyWith(isLoading: false);
      return;
    }

    _typingSession = _repo.startTypingSession(
      currentUserId: userId,
      peerId: peerId,
      onPeerTypingChanged: (typing) {
        state = state.copyWith(isPeerTyping: typing);
      },
    );

    _channel = _repo.subscribeToUserMessages(
      currentUserId: userId,
      onUpsert: (msg) {
        final belongs = (msg.senderId == userId && msg.receiverId == peerId) ||
            (msg.senderId == peerId && msg.receiverId == userId);
        if (!belongs) return;
        _upsertInState(msg);
        if (msg.senderId == peerId && msg.status != MessageStatus.read) {
          unawaited(
            _repo.markMessagesAsRead(currentUserId: userId, peerId: peerId),
          );
        }
      },
      onDelete: (id) {
        state = state.copyWith(
          messages: state.messages.where((m) => m.id != id).toList(),
        );
      },
    );

    try {
      final synced = await _repo.syncRoomMessages(userId, peerId);
      state = state.copyWith(messages: synced, isLoading: false, clearError: true);
      await _repo.markMessagesAsRead(currentUserId: userId, peerId: peerId);
      unawaited(
        ref.read(chatListNotifierProvider.notifier).markConversationRead(peerId),
      );
    } catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.toString());
    }
  }

  void _upsertInState(ChatMessage msg) {
    final list = List<ChatMessage>.from(state.messages);
    final idx = list.indexWhere((m) => m.id == msg.id);
    if (idx >= 0) {
      final existing = list[idx];
      list[idx] = msg.copyWith(
        status: MessageStatus.preserveHighest(existing.status, msg.status),
        localPath: msg.localPath ?? existing.localPath,
      );
    } else {
      list.add(msg);
      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }
    state = state.copyWith(messages: list);
  }

  void onInputChanged() => _typingSession?.notifyTyping();

  void setReplyingTo(ChatMessage? message) {
    state = message == null
        ? state.copyWith(clearReplyingTo: true)
        : state.copyWith(replyingTo: message);
  }

  Map<String, dynamic> _attachReplyMetadata(
    Map<String, dynamic> base,
    String currentUserId,
    String peerName,
  ) {
    final reply = state.replyingTo;
    if (reply == null) return base;
    return {
      ...base,
      'reply_to_id': reply.id,
      'reply_to_sender_name': reply.senderId == currentUserId ? 'You' : peerName,
      'reply_to_preview': reply.previewText,
    };
  }

  Future<void> sendMessage({
    required String content,
    required MessageType type,
    required String peerName,
    Uint8List? mediaBytes,
    String? localPath,
    Map<String, dynamic> extraMetadata = const <String, dynamic>{},
  }) async {
    final auth = ref.read(authNotifierProvider);
    final userId = auth.profile?.id;
    if (userId == null) return;

    final metadata = _attachReplyMetadata(extraMetadata, userId, peerName);
    final optimistic = ChatMessage(
      id: _repo.newMessageId(),
      senderId: userId,
      receiverId: peerId,
      content: content,
      type: type,
      status: MessageStatus.sending,
      localPath: localPath,
      metadata: metadata,
      createdAt: DateTime.now().toUtc(),
    );

    state = state.copyWith(clearReplyingTo: true);
    _upsertInState(optimistic);

    final result = await _repo.sendMessage(
      optimisticMessage: optimistic,
      mediaBytes: mediaBytes,
      isPreviewMode: auth.isPreviewMode,
    );
    _upsertInState(result);
  }

  Future<void> toggleReaction(ChatMessage message, String emoji) async {
    final auth = ref.read(authNotifierProvider);
    final userId = auth.profile?.id;
    if (userId == null) return;
    final updated = await _repo.toggleReaction(
      message: message,
      currentUserId: userId,
      emoji: emoji,
      isPreviewMode: auth.isPreviewMode,
    );
    _upsertInState(updated);
  }

  Future<void> forwardMessage(ChatMessage original, String targetPeerId) async {
    final auth = ref.read(authNotifierProvider);
    final userId = auth.profile?.id;
    if (userId == null) return;

    final forwarded = ChatMessage(
      id: _repo.newMessageId(),
      senderId: userId,
      receiverId: targetPeerId,
      content: original.content,
      type: original.type,
      status: MessageStatus.sending,
      mediaUrl: original.mediaUrl,
      localPath: original.localPath,
      metadata: {
        ...original.metadata,
        'forwarded': true,
      }..remove('reactions'),
      createdAt: DateTime.now().toUtc(),
    );

    final sent = await _repo.sendMessage(
      optimisticMessage: forwarded,
      isPreviewMode: auth.isPreviewMode,
    );
    if (targetPeerId == peerId) {
      _upsertInState(sent);
    }
  }

  Future<void> deleteForMe(ChatMessage message) async {
    await _repo.deleteForMe(message.id);
    state = state.copyWith(
      messages: state.messages.where((m) => m.id != message.id).toList(),
    );
  }

  Future<void> deleteForEveryone(ChatMessage message) async {
    final auth = ref.read(authNotifierProvider);
    final userId = auth.profile?.id;
    if (userId == null) return;
    await _repo.deleteForEveryone(
      message: message,
      currentUserId: userId,
      isPreviewMode: auth.isPreviewMode,
    );
    state = state.copyWith(
      messages: state.messages.where((m) => m.id != message.id).toList(),
    );
  }

  List<ChatMessage> _previewMessages(String userId) {
    final now = DateTime.now().toUtc();
    return [
      ChatMessage(
        id: 'preview-msg-1',
        senderId: peerId,
        receiverId: userId,
        content: 'Welcome to EC Communication V2!',
        type: MessageType.text,
        status: MessageStatus.read,
        createdAt: now.subtract(const Duration(days: 1, hours: 2)),
      ),
      ChatMessage(
        id: 'preview-msg-2',
        senderId: userId,
        receiverId: peerId,
        content: 'வணக்கம்! Swipe right on me to reply or long-press to react.',
        type: MessageType.text,
        status: MessageStatus.read,
        createdAt: now.subtract(const Duration(minutes: 4)),
      ),
    ];
  }
}

final chatRoomNotifierProvider = NotifierProvider.autoDispose
    .family<ChatRoomNotifier, ChatRoomState, String>(ChatRoomNotifier.new);
