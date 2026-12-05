import 'dart:convert';

import '../../../../core/constants/app_languages.dart';
import '../../../chats/domain/models/chat_message.dart';

/// Member of a multilingual [ChatGroup].
class GroupMember {
  const GroupMember({
    required this.userId,
    required this.displayName,
    required this.preferredLanguage,
    this.avatarUrl,
    this.role = 'member',
  });

  final String userId;
  final String displayName;
  final String preferredLanguage;
  final String? avatarUrl;
  final String role;

  Map<String, dynamic> toJson() => {
        'user_id': userId,
        'display_name': displayName,
        'preferred_language': preferredLanguage,
        'avatar_url': avatarUrl,
        'role': role,
      };

  factory GroupMember.fromJson(Map<String, dynamic> json) {
    return GroupMember(
      userId: (json['user_id'] as String?) ?? '',
      displayName: (json['display_name'] as String?) ?? 'Member',
      preferredLanguage: (json['preferred_language'] as String?) ?? 'en',
      avatarUrl: json['avatar_url'] as String?,
      role: (json['role'] as String?) ?? 'member',
    );
  }
}

/// Group conversation summary cached locally and synced via Supabase.
class ChatGroup {
  const ChatGroup({
    required this.id,
    required this.name,
    required this.createdBy,
    required this.lastMessageAt,
    this.description = '',
    this.avatarUrl,
    this.members = const [],
    this.lastMessageText = '',
    this.lastMessageSenderName,
    this.unreadCount = 0,
  });

  final String id;
  final String name;
  final String description;
  final String? avatarUrl;
  final String createdBy;
  final List<GroupMember> members;
  final String lastMessageText;
  final String? lastMessageSenderName;
  final DateTime lastMessageAt;
  final int unreadCount;

  String get initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'GP';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  List<String> get uniqueLanguages {
    final seen = <String>{};
    final out = <String>[];
    for (final m in members) {
      final code = m.preferredLanguage.trim().toLowerCase();
      if (code.isNotEmpty && seen.add(code)) {
        out.add(code);
      }
    }
    return out;
  }

  String get languageFlagsSummary =>
      uniqueLanguages.take(4).map((c) => languageByCode(c).flag).join(' ');

  factory ChatGroup.fromDbRow(Map<String, dynamic> row) {
    final rawMembers = row['members_json'] as String?;
    var parsedMembers = const <GroupMember>[];
    if (rawMembers != null && rawMembers.isNotEmpty) {
      try {
        final list = jsonDecode(rawMembers);
        if (list is List) {
          parsedMembers = list
              .whereType<Map>()
              .map((m) => GroupMember.fromJson(Map<String, dynamic>.from(m)))
              .toList();
        }
      } catch (_) {}
    }

    return ChatGroup(
      id: (row['id'] as String?) ?? '',
      name: (row['name'] as String?) ?? 'Group',
      description: (row['description'] as String?) ?? '',
      avatarUrl: row['avatar_url'] as String?,
      createdBy: (row['created_by'] as String?) ?? '',
      members: parsedMembers,
      lastMessageText: (row['last_message_text'] as String?) ?? '',
      lastMessageSenderName: row['last_message_sender_name'] as String?,
      lastMessageAt: DateTime.fromMillisecondsSinceEpoch(
        (row['last_message_at'] as int?) ?? 0,
        isUtc: true,
      ),
      unreadCount: (row['unread_count'] as int?) ?? 0,
    );
  }

  ChatGroup copyWith({
    String? id,
    String? name,
    String? description,
    String? avatarUrl,
    String? createdBy,
    List<GroupMember>? members,
    String? lastMessageText,
    String? lastMessageSenderName,
    DateTime? lastMessageAt,
    int? unreadCount,
  }) {
    return ChatGroup(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      createdBy: createdBy ?? this.createdBy,
      members: members ?? this.members,
      lastMessageText: lastMessageText ?? this.lastMessageText,
      lastMessageSenderName:
          lastMessageSenderName ?? this.lastMessageSenderName,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      unreadCount: unreadCount ?? this.unreadCount,
    );
  }
}

/// Group chat message with cached auto-translation metadata.
class GroupMessage {
  const GroupMessage({
    required this.id,
    required this.groupId,
    required this.senderId,
    required this.senderName,
    required this.senderLanguage,
    required this.content,
    required this.type,
    required this.createdAt,
    this.mediaUrl,
    this.metadata = const {},
  });

  final String id;
  final String groupId;
  final String senderId;
  final String senderName;
  final String senderLanguage;
  final String content;
  final MessageType type;
  final String? mediaUrl;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;

  String? get translatedText {
    final val = metadata['translated_text'] as String?;
    return (val != null && val.trim().isNotEmpty) ? val : null;
  }

  String? get sourceLang => metadata['source_lang'] as String?;
  String? get targetLang => metadata['target_lang'] as String?;
  String? get translationProvider => metadata['translation_provider'] as String?;

  bool get hasTranslation {
    final t = translatedText;
    return t != null && t.trim() != content.trim();
  }

  factory GroupMessage.fromSupabase(
    Map<String, dynamic> row, {
    String? senderName,
    String? senderLanguage,
  }) {
    final rawMeta = row['metadata'];
    final meta = rawMeta is Map
        ? Map<String, dynamic>.from(rawMeta)
        : <String, dynamic>{};
    return GroupMessage(
      id: (row['id'] as String?) ?? '',
      groupId: (row['group_id'] as String?) ?? '',
      senderId: (row['sender_id'] as String?) ?? '',
      senderName:
          senderName ?? (meta['sender_name'] as String?) ?? 'Member',
      senderLanguage:
          senderLanguage ?? (meta['sender_lang'] as String?) ?? 'en',
      content: (row['content'] as String?) ?? '',
      type: MessageType.fromString(row['type'] as String?),
      mediaUrl: row['media_url'] as String?,
      metadata: meta,
      createdAt:
          DateTime.tryParse((row['created_at'] as String?) ?? '')?.toUtc() ??
              DateTime.now().toUtc(),
    );
  }

  factory GroupMessage.fromDbRow(Map<String, dynamic> row) {
    final rawMeta = row['metadata_json'] as String?;
    var meta = <String, dynamic>{};
    if (rawMeta != null && rawMeta.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawMeta);
        if (decoded is Map) meta = Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }

    return GroupMessage(
      id: (row['id'] as String?) ?? '',
      groupId: (row['group_id'] as String?) ?? '',
      senderId: (row['sender_id'] as String?) ?? '',
      senderName: (row['sender_name'] as String?) ?? 'Member',
      senderLanguage: (row['sender_language'] as String?) ?? 'en',
      content: (row['content'] as String?) ?? '',
      type: MessageType.fromString(row['type'] as String?),
      mediaUrl: row['media_url'] as String?,
      metadata: meta,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (row['created_at'] as int?) ?? 0,
        isUtc: true,
      ),
    );
  }

  GroupMessage copyWith({
    String? id,
    String? groupId,
    String? senderId,
    String? senderName,
    String? senderLanguage,
    String? content,
    MessageType? type,
    String? mediaUrl,
    Map<String, dynamic>? metadata,
    DateTime? createdAt,
  }) {
    return GroupMessage(
      id: id ?? this.id,
      groupId: groupId ?? this.groupId,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      senderLanguage: senderLanguage ?? this.senderLanguage,
      content: content ?? this.content,
      type: type ?? this.type,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      metadata: metadata ?? this.metadata,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
