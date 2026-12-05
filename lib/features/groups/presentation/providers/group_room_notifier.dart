import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../../chats/domain/models/chat_message.dart';
import '../../data/group_repository.dart';
import '../../domain/models/group_models.dart';
import 'groups_notifier.dart';

/// UI state for an open multilingual [GroupChatRoomScreen].
class GroupRoomState {
  const GroupRoomState({
    this.group,
    this.messages = const [],
    this.isLoading = false,
    this.errorMessage,
  });

  final ChatGroup? group;
  final List<GroupMessage> messages;
  final bool isLoading;
  final String? errorMessage;

  GroupRoomState copyWith({
    ChatGroup? group,
    List<GroupMessage>? messages,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return GroupRoomState(
      group: group ?? this.group,
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages local-first messages, filtered Realtime sync, and automatic
/// per-member translation into the current user's preferred language.
class GroupRoomNotifier extends Notifier<GroupRoomState> {
  GroupRoomNotifier(this.groupId);

  final String groupId;
  RealtimeChannel? _channel;

  GroupRepository get _repo => ref.read(groupRepositoryProvider);

  @override
  GroupRoomState build() {
    final repo = ref.read(groupRepositoryProvider);
    final auth = ref.watch(authNotifierProvider);
    final profile = auth.profile;

    ref.onDispose(() {
      final channel = _channel;
      _channel = null;
      if (channel != null) {
        unawaited(repo.removeChannel(channel));
      }
    });

    if (profile == null) return const GroupRoomState();

    Future.microtask(
      () => _init(
        userId: profile.id,
        preferredLang: profile.preferredLanguage,
        isPreviewMode: auth.isPreviewMode,
      ),
    );
    return const GroupRoomState(isLoading: true);
  }

  Future<void> _init({
    required String userId,
    required String preferredLang,
    required bool isPreviewMode,
  }) async {
    final groups = ref.read(groupsNotifierProvider).groups;
    final group = groups.cast<ChatGroup?>().firstWhere(
          (g) => g?.id == groupId,
          orElse: () => null,
        );

    final local = await _repo.loadLocalGroupMessages(groupId);
    if (local.isNotEmpty) {
      state = state.copyWith(group: group, messages: local, isLoading: false);
      unawaited(_translateIncomingList(local, userId, preferredLang));
    } else if (isPreviewMode) {
      final seeded = _previewMessages(groupId);
      state = state.copyWith(group: group, messages: seeded, isLoading: false);
      unawaited(_translateIncomingList(seeded, userId, preferredLang));
      return;
    }

    if (isPreviewMode) return;

    final memberMap = {
      for (final m in group?.members ?? const <GroupMember>[]) m.userId: m,
    };

    _channel = _repo.subscribeToGroupMessages(
      groupId: groupId,
      onInsertOrUpdate: (row) {
        final member = memberMap[row['sender_id'] as String];
        final incoming = GroupMessage.fromSupabase(
          row,
          senderName: member?.displayName,
          senderLanguage: member?.preferredLanguage,
        );
        _upsertLocalState(incoming);
        if (incoming.senderId != userId) {
          unawaited(_translateAndApply(incoming, preferredLang));
        }
      },
    );

    try {
      final remote = await _repo.fetchGroupMessages(
        groupId,
        memberMap: memberMap,
      );
      state = state.copyWith(group: group, messages: remote, isLoading: false);
      unawaited(_translateIncomingList(remote, userId, preferredLang));
    } catch (e) {
      state = state.copyWith(
        group: group,
        isLoading: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> _translateIncomingList(
    List<GroupMessage> items,
    String currentUserId,
    String targetLang,
  ) async {
    for (final msg in items) {
      if (msg.senderId == currentUserId) continue;
      if (msg.targetLang == targetLang && msg.translatedText != null) continue;
      await _translateAndApply(msg, targetLang);
    }
  }

  Future<void> _translateAndApply(
    GroupMessage msg,
    String targetLang, {
    bool forceGemini = false,
  }) async {
    final translated = await _repo.translateGroupMessage(
      message: msg,
      targetLang: targetLang,
      forceGemini: forceGemini,
    );
    if (translated.metadata != msg.metadata) {
      _upsertLocalState(translated);
    }
  }

  void _upsertLocalState(GroupMessage msg) {
    final list = List<GroupMessage>.from(state.messages);
    final idx = list.indexWhere((m) => m.id == msg.id);
    if (idx >= 0) {
      list[idx] = msg;
    } else {
      list.add(msg);
      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }
    state = state.copyWith(messages: list);
  }

  Future<void> sendText(String content) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return;

    final auth = ref.read(authNotifierProvider);
    final me = auth.profile;
    if (me == null) return;

    final sent = await _repo.sendGroupMessage(
      groupId: groupId,
      senderId: me.id,
      senderName: me.name,
      senderLanguage: me.preferredLanguage,
      content: trimmed,
      type: MessageType.text,
    );
    _upsertLocalState(sent);
    ref.read(groupsNotifierProvider.notifier).updateGroupLastMessage(
          groupId: groupId,
          text: trimmed,
          senderName: me.name,
          timestamp: sent.createdAt,
        );
  }

  Future<bool> smartAiRetranslate(GroupMessage message) async {
    final targetLang =
        ref.read(authNotifierProvider).profile?.preferredLanguage ?? 'en';
    final updated = await _repo.translateGroupMessage(
      message: message,
      targetLang: targetLang,
      forceGemini: true,
    );
    if (updated.translationProvider == 'gemini') {
      _upsertLocalState(updated);
      return true;
    }
    return false;
  }

  List<GroupMessage> _previewMessages(String gid) {
    final now = DateTime.now().toUtc();
    return [
      GroupMessage(
        id: 'preview-gm-1',
        groupId: gid,
        senderId: 'preview-peer-1',
        senderName: 'Arjun Kumar',
        senderLanguage: 'ta',
        content: 'வணக்கம் நண்பர்களே! எல்லாரும் எப்படி இருக்கீங்க?',
        type: MessageType.text,
        createdAt: now.subtract(const Duration(minutes: 12)),
      ),
      GroupMessage(
        id: 'preview-gm-2',
        groupId: gid,
        senderId: 'preview-peer-3',
        senderName: 'Carlos Rivera',
        senderLanguage: 'es',
        content: '¡Hola amigos! ¿Nos reunimos hoy a las 8?',
        type: MessageType.text,
        createdAt: now.subtract(const Duration(minutes: 6)),
      ),
      GroupMessage(
        id: 'preview-gm-3',
        groupId: gid,
        senderId: 'preview-peer-2',
        senderName: 'Aiko Tanaka',
        senderLanguage: 'ja',
        content: 'こんにちは！今夜みんなで通話しよう！',
        type: MessageType.text,
        createdAt: now.subtract(const Duration(minutes: 2)),
      ),
    ];
  }
}

final groupRoomNotifierProvider = NotifierProvider.autoDispose
    .family<GroupRoomNotifier, GroupRoomState, String>(GroupRoomNotifier.new);
