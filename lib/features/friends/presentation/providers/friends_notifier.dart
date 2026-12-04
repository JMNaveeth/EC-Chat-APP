import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/domain/models/user_profile.dart';
import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../data/friends_repository.dart';
import '../../domain/models/friend_request_item.dart';

/// State for the Friends tab and Friend Requests screen.
class FriendsState {
  const FriendsState({
    this.friends = const [],
    this.requests = const [],
    this.isLoading = false,
    this.isActionBusy = false,
    this.errorMessage,
  });

  final List<UserProfile> friends;
  final List<FriendRequestItem> requests;
  final bool isLoading;
  final bool isActionBusy;
  final String? errorMessage;

  List<FriendRequestItem> get incomingRequests => requests
      .where((r) => r.direction == FriendRequestDirection.incoming)
      .toList();

  List<FriendRequestItem> get outgoingRequests => requests
      .where((r) => r.direction == FriendRequestDirection.outgoing)
      .toList();

  int get pendingIncomingCount => incomingRequests.length;

  FriendsState copyWith({
    List<UserProfile>? friends,
    List<FriendRequestItem>? requests,
    bool? isLoading,
    bool? isActionBusy,
    String? errorMessage,
    bool clearError = false,
  }) {
    return FriendsState(
      friends: friends ?? this.friends,
      requests: requests ?? this.requests,
      isLoading: isLoading ?? this.isLoading,
      isActionBusy: isActionBusy ?? this.isActionBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages friends list, pending requests, and QR/ID friend actions.
class FriendsNotifier extends Notifier<FriendsState> {
  FriendsRepository get _repo => ref.read(friendsRepositoryProvider);

  @override
  FriendsState build() {
    ref.watch(authNotifierProvider.select((s) => s.profile?.id));
    return const FriendsState();
  }

  Future<void> refresh() async {
    final auth = ref.read(authNotifierProvider);
    final userId = auth.profile?.id;
    if (userId == null || auth.isPreviewMode) {
      state = const FriendsState();
      return;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final results = await Future.wait([
        _repo.fetchFriends(userId),
        _repo.fetchFriendRequests(userId),
      ]);
      state = state.copyWith(
        friends: results[0] as List<UserProfile>,
        requests: results[1] as List<FriendRequestItem>,
        isLoading: false,
      );
    } catch (error) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.toString(),
      );
    }
  }

  Future<void> sendRequest(String rawProfileId) async {
    final auth = ref.read(authNotifierProvider);
    final userId = auth.profile?.id;
    if (userId == null || auth.isPreviewMode) {
      throw const FriendsFailure(
        'Friend requests require a live Supabase connection.',
      );
    }

    state = state.copyWith(isActionBusy: true);
    try {
      await _repo.sendFriendRequest(
        currentUserId: userId,
        rawProfileId: rawProfileId,
      );
      await refresh();
    } finally {
      state = state.copyWith(isActionBusy: false);
    }
  }

  Future<void> acceptRequest(FriendRequestItem item) async {
    final userId = ref.read(authNotifierProvider).profile?.id;
    if (userId == null) return;

    state = state.copyWith(isActionBusy: true);
    try {
      await _repo.acceptFriendRequest(
        currentUserId: userId,
        request: item,
      );
      await refresh();
    } finally {
      state = state.copyWith(isActionBusy: false);
    }
  }

  Future<void> declineRequest(String requestId) async {
    state = state.copyWith(isActionBusy: true);
    try {
      await _repo.declineFriendRequest(requestId);
      await refresh();
    } finally {
      state = state.copyWith(isActionBusy: false);
    }
  }

  Future<void> cancelRequest(String requestId) async {
    state = state.copyWith(isActionBusy: true);
    try {
      await _repo.cancelFriendRequest(requestId);
      await refresh();
    } finally {
      state = state.copyWith(isActionBusy: false);
    }
  }
}

final friendsNotifierProvider = NotifierProvider<FriendsNotifier, FriendsState>(
  FriendsNotifier.new,
);
