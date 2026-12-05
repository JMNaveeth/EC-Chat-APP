import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/domain/models/user_profile.dart';
import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../data/group_repository.dart';
import '../../data/local_group_db_extensions.dart';
import '../../domain/models/group_models.dart';
import '../../../chats/data/local_chat_db.dart';

/// State for all multilingual groups joined by the current user.
class GroupsState {
  const GroupsState({
    this.groups = const [],
    this.isLoading = false,
    this.errorMessage,
  });

  final List<ChatGroup> groups;
  final bool isLoading;
  final String? errorMessage;

  List<ChatGroup> filtered(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return groups;
    return groups.where((g) {
      return g.name.toLowerCase().contains(q) ||
          g.lastMessageText.toLowerCase().contains(q);
    }).toList();
  }

  GroupsState copyWith({
    List<ChatGroup>? groups,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return GroupsState(
      groups: groups ?? this.groups,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages offline-first group list, group creation, and unread/last-message state.
class GroupsNotifier extends Notifier<GroupsState> {
  GroupRepository get _repo => ref.read(groupRepositoryProvider);
  LocalChatDb get _db => ref.read(localChatDbProvider);

  @override
  GroupsState build() {
    final auth = ref.watch(authNotifierProvider);
    final profile = auth.profile;
    if (profile == null) return const GroupsState();

    if (auth.isPreviewMode) {
      return GroupsState(groups: _previewGroups(profile));
    }

    Future.microtask(() => _bootstrap(profile.id));
    return const GroupsState(isLoading: true);
  }

  Future<void> _bootstrap(String userId) async {
    final cached = await _repo.loadLocalGroups();
    if (cached.isNotEmpty) {
      state = state.copyWith(groups: cached, isLoading: false);
    }
    await refresh();
  }

  Future<void> refresh() async {
    final auth = ref.read(authNotifierProvider);
    final profile = auth.profile;
    if (profile == null) return;

    if (auth.isPreviewMode) {
      state = state.copyWith(
        groups: _previewGroups(profile),
        isLoading: false,
        clearError: true,
      );
      return;
    }

    try {
      final groups = await _repo.fetchGroups(profile.id);
      state = state.copyWith(
        groups: groups,
        isLoading: false,
        clearError: true,
      );
    } catch (e) {
      final cached = await _repo.loadLocalGroups();
      state = state.copyWith(
        groups: cached,
        isLoading: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<ChatGroup> createGroup({
    required String name,
    String description = '',
    required List<UserProfile> selectedFriends,
  }) async {
    final auth = ref.read(authNotifierProvider);
    final creator = auth.profile;
    if (creator == null) {
      throw StateError('You must be signed in to create a group.');
    }

    final created = await _repo.createGroup(
      name: name,
      description: description,
      creator: creator,
      selectedFriends: selectedFriends,
    );
    final updated = [created, ...state.groups];
    state = state.copyWith(groups: updated);
    return created;
  }

  Future<void> markGroupRead(String groupId) async {
    await _db.resetGroupUnread(groupId);
    final updated = state.groups
        .map((g) => g.id == groupId ? g.copyWith(unreadCount: 0) : g)
        .toList();
    state = state.copyWith(groups: updated);
  }

  void updateGroupLastMessage({
    required String groupId,
    required String text,
    required String senderName,
    required DateTime timestamp,
  }) {
    final list = List<ChatGroup>.from(state.groups);
    final idx = list.indexWhere((g) => g.id == groupId);
    if (idx < 0) return;

    final nextGroup = list[idx].copyWith(
      lastMessageText: text,
      lastMessageSenderName: senderName,
      lastMessageAt: timestamp,
    );
    list[idx] = nextGroup;
    list.sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
    state = state.copyWith(groups: list);
    unawaited(_db.upsertGroup(nextGroup));
  }

  List<ChatGroup> _previewGroups(UserProfile me) {
    final now = DateTime.now().toUtc();
    return [
      ChatGroup(
        id: 'preview-group-1',
        name: 'Global Friends 🌍',
        description: 'Multilingual hangout — everyone reads in their own language!',
        createdBy: me.id,
        members: [
          GroupMember(
            userId: me.id,
            displayName: me.name,
            preferredLanguage: me.preferredLanguage,
            role: 'admin',
          ),
          const GroupMember(
            userId: 'preview-peer-1',
            displayName: 'Arjun Kumar',
            preferredLanguage: 'ta',
          ),
          const GroupMember(
            userId: 'preview-peer-2',
            displayName: 'Aiko Tanaka',
            preferredLanguage: 'ja',
          ),
          const GroupMember(
            userId: 'preview-peer-3',
            displayName: 'Carlos Rivera',
            preferredLanguage: 'es',
          ),
        ],
        lastMessageText: 'こんにちは！今夜みんなで通話しよう！',
        lastMessageSenderName: 'Aiko Tanaka',
        lastMessageAt: now.subtract(const Duration(minutes: 2)),
        unreadCount: 3,
      ),
    ];
  }
}

final groupsNotifierProvider = NotifierProvider<GroupsNotifier, GroupsState>(
  GroupsNotifier.new,
);
