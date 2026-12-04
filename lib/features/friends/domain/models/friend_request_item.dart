import '../../../auth/domain/models/user_profile.dart';

/// Direction of a pending friend request relative to the current user.
enum FriendRequestDirection {
  incoming,
  outgoing,
}

/// Domain model pairing a `friend_requests` row with the counterpart [UserProfile].
class FriendRequestItem {
  const FriendRequestItem({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.status,
    required this.createdAt,
    required this.direction,
    this.otherUser,
  });

  final String id;
  final String senderId;
  final String receiverId;
  final String status;
  final DateTime createdAt;
  final FriendRequestDirection direction;
  final UserProfile? otherUser;
}
