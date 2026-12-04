import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env_config.dart';
import '../../auth/domain/models/user_profile.dart';
import '../domain/models/friend_request_item.dart';

/// User-facing exception thrown by [FriendsRepository] operations.
class FriendsFailure implements Exception {
  const FriendsFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Manages friends, QR/ID friend requests, and batch profile queries.
class FriendsRepository {
  FriendsRepository([this._injectedClient]);

  final SupabaseClient? _injectedClient;

  static final RegExp profileIdPattern = RegExp(r'^EC-[A-Z0-9]{8}$');
  static final RegExp _extractPattern = RegExp(r'EC-[A-Z0-9]{8}');

  /// Extracts a normalized `EC-XXXXXXXX` Profile ID from raw input or `ecchat://add/...`.
  static String? extractProfileId(String raw) {
    final upper = raw.trim().toUpperCase();
    if (profileIdPattern.hasMatch(upper)) {
      return upper;
    }
    final match = _extractPattern.firstMatch(upper);
    return match?.group(0);
  }

  SupabaseClient get _client {
    if (_injectedClient != null) return _injectedClient;
    if (!EnvConfig.isSupabaseConfigured) {
      throw const FriendsFailure('Supabase is not configured.');
    }
    try {
      return Supabase.instance.client;
    } catch (_) {
      throw const FriendsFailure('Supabase client is not initialized.');
    }
  }

  /// Batch-fetches all friend profiles using `.inFilter('id', friendIds)`.
  Future<List<UserProfile>> fetchFriends(String currentUserId) async {
    try {
      final rows = await _client
          .from('friends')
          .select('friend_id')
          .eq('user_id', currentUserId);
      final friendIds = rows
          .map((r) => r['friend_id'] as String?)
          .whereType<String>()
          .toSet()
          .toList();
      if (friendIds.isEmpty) return const [];

      final profileRows = await _client
          .from('profiles')
          .select()
          .inFilter('id', friendIds)
          .order('name');
      return profileRows.map(UserProfile.fromJson).toList();
    } on PostgrestException catch (e) {
      throw FriendsFailure(e.message);
    } on FriendsFailure {
      rethrow;
    } catch (e) {
      throw FriendsFailure('Unable to load friends: $e');
    }
  }

  /// Fetches pending incoming & outgoing requests with a single batch `.inFilter` profile lookup.
  Future<List<FriendRequestItem>> fetchFriendRequests(String currentUserId) async {
    try {
      final rows = await _client
          .from('friend_requests')
          .select()
          .eq('status', 'pending')
          .or('sender_id.eq.$currentUserId,receiver_id.eq.$currentUserId')
          .order('created_at', ascending: false);

      if (rows.isEmpty) return const [];

      final otherIds = <String>{};
      for (final row in rows) {
        final senderId = row['sender_id'] as String;
        final receiverId = row['receiver_id'] as String;
        otherIds.add(senderId == currentUserId ? receiverId : senderId);
      }

      final profilesById = <String, UserProfile>{};
      if (otherIds.isNotEmpty) {
        final profileRows = await _client
            .from('profiles')
            .select()
            .inFilter('id', otherIds.toList());
        for (final p in profileRows) {
          final profile = UserProfile.fromJson(p);
          profilesById[profile.id] = profile;
        }
      }

      return rows.map((row) {
        final senderId = row['sender_id'] as String;
        final receiverId = row['receiver_id'] as String;
        final isIncoming = receiverId == currentUserId;
        final otherId = isIncoming ? senderId : receiverId;
        final createdAt = DateTime.tryParse(
              (row['created_at'] as String?) ?? '',
            ) ??
            DateTime.now();

        return FriendRequestItem(
          id: row['id'] as String,
          senderId: senderId,
          receiverId: receiverId,
          status: (row['status'] as String?) ?? 'pending',
          createdAt: createdAt,
          direction: isIncoming
              ? FriendRequestDirection.incoming
              : FriendRequestDirection.outgoing,
          otherUser: profilesById[otherId],
        );
      }).toList();
    } on PostgrestException catch (e) {
      throw FriendsFailure(e.message);
    } on FriendsFailure {
      rethrow;
    } catch (e) {
      throw FriendsFailure('Unable to load friend requests: $e');
    }
  }

  Future<void> sendFriendRequest({
    required String currentUserId,
    required String rawProfileId,
  }) async {
    final normalized = extractProfileId(rawProfileId);
    if (normalized == null) {
      throw const FriendsFailure('Enter a valid ID like EC-12AB34CD.');
    }

    try {
      final targetRow = await _client
          .from('profiles')
          .select()
          .eq('profile_id', normalized)
          .maybeSingle();
      if (targetRow == null) {
        throw FriendsFailure('No user found with ID $normalized.');
      }

      final targetUser = UserProfile.fromJson(targetRow);
      if (targetUser.id == currentUserId) {
        throw const FriendsFailure('You cannot add yourself as a friend.');
      }

      final existingFriend = await _client
          .from('friends')
          .select('id')
          .eq('user_id', currentUserId)
          .eq('friend_id', targetUser.id)
          .maybeSingle();
      if (existingFriend != null) {
        throw FriendsFailure('${targetUser.name} is already in your friends list.');
      }

      final reversePending = await _client
          .from('friend_requests')
          .select('id')
          .eq('sender_id', targetUser.id)
          .eq('receiver_id', currentUserId)
          .eq('status', 'pending')
          .maybeSingle();
      if (reversePending != null) {
        throw FriendsFailure(
          '${targetUser.name} already sent you a request. Check Requests!',
        );
      }

      await _client.from('friend_requests').upsert(
        {
          'sender_id': currentUserId,
          'receiver_id': targetUser.id,
          'status': 'pending',
        },
        onConflict: 'sender_id,receiver_id',
      );
    } on PostgrestException catch (e) {
      throw FriendsFailure(e.message);
    } on FriendsFailure {
      rethrow;
    } catch (e) {
      throw FriendsFailure('Failed to send friend request: $e');
    }
  }

  /// Accepts an incoming request, creates bidirectional friendship rows,
  /// and inserts a welcome message.
  Future<void> acceptFriendRequest({
    required String currentUserId,
    required FriendRequestItem request,
  }) async {
    try {
      await _client
          .from('friend_requests')
          .update({'status': 'accepted'})
          .eq('id', request.id);

      await _client.from('friends').upsert(
        [
          {'user_id': currentUserId, 'friend_id': request.senderId},
          {'user_id': request.senderId, 'friend_id': currentUserId},
        ],
        onConflict: 'user_id,friend_id',
      );

      await _client.from('messages').insert({
        'sender_id': currentUserId,
        'receiver_id': request.senderId,
        'content': 'You are now connected on EC Communication V2! Say hello 👋',
        'type': 'system',
        'status': 'sent',
      });
    } on PostgrestException catch (e) {
      throw FriendsFailure(e.message);
    } on FriendsFailure {
      rethrow;
    } catch (e) {
      throw FriendsFailure('Failed to accept request: $e');
    }
  }

  Future<void> declineFriendRequest(String requestId) async {
    try {
      await _client
          .from('friend_requests')
          .update({'status': 'rejected'})
          .eq('id', requestId);
    } on PostgrestException catch (e) {
      throw FriendsFailure(e.message);
    } catch (e) {
      throw FriendsFailure('Failed to decline request: $e');
    }
  }

  Future<void> cancelFriendRequest(String requestId) async {
    try {
      await _client.from('friend_requests').delete().eq('id', requestId);
    } on PostgrestException catch (e) {
      throw FriendsFailure(e.message);
    } catch (e) {
      throw FriendsFailure('Failed to cancel request: $e');
    }
  }
}

final friendsRepositoryProvider = Provider<FriendsRepository>(
  (ref) => FriendsRepository(),
);
