import '../../../auth/domain/models/user_profile.dart';
import 'chat_message.dart';

/// Cached conversation summary displayed on the Chats tab.
class ChatConversation {
  const ChatConversation({
    required this.peerId,
    required this.peerProfileId,
    required this.peerName,
    required this.peerLanguage,
    required this.lastMessageText,
    required this.lastMessageType,
    required this.lastMessageStatus,
    required this.lastMessageAt,
    this.peerAvatarUrl,
    this.peerIsOnline = false,
    this.peerLastSeen,
    this.lastMessageId,
    this.lastMessageSenderId,
    this.unreadCount = 0,
  });

  final String peerId;
  final String peerProfileId;
  final String peerName;
  final String? peerAvatarUrl;
  final String peerLanguage;
  final bool peerIsOnline;
  final DateTime? peerLastSeen;
  final String? lastMessageId;
  final String lastMessageText;
  final MessageType lastMessageType;
  final MessageStatus lastMessageStatus;
  final String? lastMessageSenderId;
  final DateTime lastMessageAt;
  final int unreadCount;

  String get initials {
    final trimmed = peerName.trim();
    if (trimmed.isEmpty) return 'EC';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  factory ChatConversation.fromPeer(UserProfile peer) {
    return ChatConversation(
      peerId: peer.id,
      peerProfileId: peer.profileId,
      peerName: peer.name.isEmpty ? peer.profileId : peer.name,
      peerAvatarUrl: peer.profileImageUrl,
      peerLanguage: peer.preferredLanguage,
      peerIsOnline: peer.isOnline,
      peerLastSeen: peer.lastSeen,
      lastMessageText: 'Tap to start chatting',
      lastMessageType: MessageType.system,
      lastMessageStatus: MessageStatus.sent,
      lastMessageAt: peer.lastSeen ?? DateTime.now().toUtc(),
    );
  }

  factory ChatConversation.fromDbRow(Map<String, dynamic> row) {
    final lastSeenMs = row['peer_last_seen'] as int?;
    return ChatConversation(
      peerId: (row['peer_id'] as String?) ?? '',
      peerProfileId: (row['peer_profile_id'] as String?) ?? '',
      peerName: (row['peer_name'] as String?) ?? '',
      peerAvatarUrl: row['peer_avatar_url'] as String?,
      peerLanguage: (row['peer_language'] as String?) ?? 'en',
      peerIsOnline: ((row['peer_is_online'] as int?) ?? 0) == 1,
      peerLastSeen: lastSeenMs != null
          ? DateTime.fromMillisecondsSinceEpoch(lastSeenMs, isUtc: true)
          : null,
      lastMessageId: row['last_message_id'] as String?,
      lastMessageText: (row['last_message_text'] as String?) ?? '',
      lastMessageType: MessageType.fromString(row['last_message_type'] as String?),
      lastMessageStatus: MessageStatus.fromString(
        row['last_message_status'] as String?,
      ),
      lastMessageSenderId: row['last_message_sender_id'] as String?,
      lastMessageAt: DateTime.fromMillisecondsSinceEpoch(
        (row['last_message_at'] as int?) ?? 0,
        isUtc: true,
      ),
      unreadCount: (row['unread_count'] as int?) ?? 0,
    );
  }

  ChatConversation copyWith({
    String? peerId,
    String? peerProfileId,
    String? peerName,
    String? peerAvatarUrl,
    String? peerLanguage,
    bool? peerIsOnline,
    DateTime? peerLastSeen,
    String? lastMessageId,
    String? lastMessageText,
    MessageType? lastMessageType,
    MessageStatus? lastMessageStatus,
    String? lastMessageSenderId,
    DateTime? lastMessageAt,
    int? unreadCount,
  }) {
    return ChatConversation(
      peerId: peerId ?? this.peerId,
      peerProfileId: peerProfileId ?? this.peerProfileId,
      peerName: peerName ?? this.peerName,
      peerAvatarUrl: peerAvatarUrl ?? this.peerAvatarUrl,
      peerLanguage: peerLanguage ?? this.peerLanguage,
      peerIsOnline: peerIsOnline ?? this.peerIsOnline,
      peerLastSeen: peerLastSeen ?? this.peerLastSeen,
      lastMessageId: lastMessageId ?? this.lastMessageId,
      lastMessageText: lastMessageText ?? this.lastMessageText,
      lastMessageType: lastMessageType ?? this.lastMessageType,
      lastMessageStatus: lastMessageStatus ?? this.lastMessageStatus,
      lastMessageSenderId: lastMessageSenderId ?? this.lastMessageSenderId,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      unreadCount: unreadCount ?? this.unreadCount,
    );
  }
}
