import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../../friends/data/friends_repository.dart';
import '../../data/chat_repository.dart';
import '../../data/local_chat_db.dart';
import '../../domain/models/chat_conversation.dart';
import '../../domain/models/chat_message.dart';

/// Immutable UI state for [ChatListScreen].
class ChatListState {
  const ChatListState({
    this.conversations = const [],
    this.searchQuery = '',
    this.isLoading = false,
    this.errorMessage,
  });

  final List<ChatConversation> conversations;
  final String searchQuery;
  final bool isLoading;
  final String? errorMessage;

  List<ChatConversation> get filteredConversations {
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty) return conversations;
    return conversations.where((c) {
      return c.peerName.toLowerCase().contains(q) ||
          c.peerProfileId.toLowerCase().contains(q) ||
          c.lastMessageText.toLowerCase().contains(q);
    }).toList();
  }

  ChatListState copyWith({
    List<ChatConversation>? conversations,
    String? searchQuery,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ChatListState(
      conversations: conversations ?? this.conversations,
      searchQuery: searchQuery ?? this.searchQuery,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Offline-first conversation list notifier with filtered Realtime and outbox sync.
class ChatListNotifier extends Notifier<ChatListState> {
  RealtimeChannel? _channel;

  ChatRepository get _chatRepo => ref.read(chatRepositoryProvider);
  FriendsRepository get _friendsRepo => ref.read(friendsRepositoryProvider);
  LocalChatDb get _db => ref.read(localChatDbProvider);

  @override
  ChatListState build() {
    final repo = ref.read(chatRepositoryProvider);
    final auth = ref.watch(authNotifierProvider);
    final userId = auth.profile?.id;
    ref.onDispose(() {
      final channel = _channel;
      _channel = null;
      if (channel != null) {
        unawaited(repo.removeChannel(channel));
      }
    });

    if (userId == null) {
      return const ChatListState();
    }
    if (auth.isPreviewMode) {
      return ChatListState(conversations: _previewConversations(userId));
    }

    Future.microtask(() => _bootstrap(userId));
    return const ChatListState(isLoading: true);
  }

  Future<void> _bootstrap(String userId) async {
    final cached = await _chatRepo.loadLocalConversations();
    if (cached.isNotEmpty) {
      state = state.copyWith(conversations: cached, isLoading: false);
    }
    _subscribeRealtime(userId);
    await retryOutbox();
    await refresh();
  }

  void _subscribeRealtime(String userId) {
    unawaited(_chatRepo.removeChannel(_channel));
    _channel = _chatRepo.subscribeToUserMessages(
      currentUserId: userId,
      onUpsert: (message) {
        if (message.receiverId == userId &&
            message.status == MessageStatus.sent) {
          unawaited(
            _chatRepo.markMessagesAsDelivered(
              currentUserId: userId,
              senderId: message.senderId,
            ),
          );
        }
        unawaited(_applyMessageToConversation(userId, message));
      },
      onDelete: (_) => unawaited(refresh()),
    );
  }

  Future<void> _applyMessageToConversation(
    String userId,
    ChatMessage message,
  ) async {
    final peerId =
        message.senderId == userId ? message.receiverId : message.senderId;
    final list = List<ChatConversation>.from(state.conversations);
    final idx = list.indexWhere((c) => c.peerId == peerId);
    if (idx < 0) {
      await refresh();
      return;
    }

    final existing = list[idx];
    final isIncoming = message.receiverId == userId;
    final nextUnread = isIncoming && message.status != MessageStatus.read
        ? existing.unreadCount + 1
        : existing.unreadCount;

    final updated = existing.copyWith(
      lastMessageId: message.id,
      lastMessageText: message.previewText,
      lastMessageType: message.type,
      lastMessageStatus: message.id == existing.lastMessageId
          ? MessageStatus.preserveHighest(
              existing.lastMessageStatus,
              message.status,
            )
          : message.status,
      lastMessageSenderId: message.senderId,
      lastMessageAt: message.createdAt,
      unreadCount: nextUnread,
    );
    await _db.upsertConversation(updated);
    list[idx] = updated;
    list.sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
    state = state.copyWith(conversations: list);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  Future<void> refresh() async {
    final auth = ref.read(authNotifierProvider);
    final userId = auth.profile?.id;
    if (userId == null) return;
    if (auth.isPreviewMode) {
      state = state.copyWith(
        conversations: _previewConversations(userId),
        isLoading: false,
      );
      return;
    }

    try {
      final friends = await _friendsRepo.fetchFriends(userId);
      final synced = await _chatRepo.syncConversations(userId, friends);
      state = state.copyWith(
        conversations: synced,
        isLoading: false,
        clearError: true,
      );
    } catch (error) {
      final local = await _chatRepo.loadLocalConversations();
      state = state.copyWith(
        conversations: local,
        isLoading: false,
        errorMessage: error.toString(),
      );
    }
  }

  Future<void> retryOutbox() async {
    final auth = ref.read(authNotifierProvider);
    final userId = auth.profile?.id;
    if (userId == null || auth.isPreviewMode) return;
    final flushed = await _chatRepo.flushOutbox(userId);
    if (flushed > 0) {
      await refresh();
    }
  }

  Future<void> markConversationRead(String peerId) async {
    final auth = ref.read(authNotifierProvider);
    final userId = auth.profile?.id;
    if (userId == null) return;
    if (!auth.isPreviewMode) {
      await _chatRepo.markMessagesAsRead(currentUserId: userId, peerId: peerId);
    }
    final updated = state.conversations
        .map((c) => c.peerId == peerId ? c.copyWith(unreadCount: 0) : c)
        .toList();
    state = state.copyWith(conversations: updated);
  }

  List<ChatConversation> _previewConversations(String currentUserId) {
    final now = DateTime.now().toUtc();
    return [
      ChatConversation(
        peerId: 'preview-peer-1',
        peerProfileId: 'EC-TAMIL001',
        peerName: 'Arjun Kumar',
        peerLanguage: 'ta',
        peerIsOnline: true,
        lastMessageText: 'வணக்கம்! EC Communication V2 ready!',
        lastMessageType: MessageType.text,
        lastMessageStatus: MessageStatus.read,
        lastMessageSenderId: currentUserId,
        lastMessageAt: now.subtract(const Duration(minutes: 4)),
        unreadCount: 0,
      ),
      ChatConversation(
        peerId: 'preview-peer-2',
        peerProfileId: 'EC-TOKYO002',
        peerName: 'Aiko Tanaka',
        peerLanguage: 'ja',
        peerIsOnline: false,
        peerLastSeen: now.subtract(const Duration(hours: 2)),
        lastMessageText: '📷 Shared a photo from Shibuya',
        lastMessageType: MessageType.image,
        lastMessageStatus: MessageStatus.delivered,
        lastMessageSenderId: 'preview-peer-2',
        lastMessageAt: now.subtract(const Duration(hours: 1)),
        unreadCount: 2,
      ),
    ];
  }
}

final chatListNotifierProvider =
    NotifierProvider<ChatListNotifier, ChatListState>(ChatListNotifier.new);
