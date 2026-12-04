import 'dart:convert';

/// Supported message content types.
enum MessageType {
  text('text'),
  image('image'),
  audio('audio'),
  file('file'),
  location('location'),
  contact('contact'),
  system('system');

  const MessageType(this.value);
  final String value;

  static MessageType fromString(String? raw) {
    final normalized = (raw ?? 'text').trim().toLowerCase();
    for (final item in values) {
      if (item.value == normalized) return item;
    }
    return MessageType.text;
  }
}

/// Ordered delivery/read lifecycle statuses (`sending` < `sent` < `delivered` < `read`).
enum MessageStatus {
  sending('sending', 0),
  sent('sent', 1),
  delivered('delivered', 2),
  read('read', 3);

  const MessageStatus(this.value, this.rank);
  final String value;
  final int rank;

  static MessageStatus fromString(String? raw) {
    final normalized = (raw ?? 'sent').trim().toLowerCase();
    for (final item in values) {
      if (item.value == normalized) return item;
    }
    return MessageStatus.sent;
  }

  /// Never downgrades `delivered` or `read` back to `sent` or `sending`.
  static MessageStatus preserveHighest(
    MessageStatus current,
    MessageStatus incoming,
  ) {
    return current.rank >= incoming.rank ? current : incoming;
  }
}

/// Immutable chat message supporting cloud sync, offline cache, replies,
/// reactions, and rich attachments.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.content,
    required this.type,
    required this.status,
    required this.createdAt,
    this.mediaUrl,
    this.localPath,
    this.metadata = const <String, dynamic>{},
    this.deletedForMe = false,
  });

  final String id;
  final String senderId;
  final String receiverId;
  final String content;
  final MessageType type;
  final MessageStatus status;
  final String? mediaUrl;
  final String? localPath;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;
  final bool deletedForMe;

  String? get replyToId => metadata['reply_to_id'] as String?;
  String? get replyToSenderName => metadata['reply_to_sender_name'] as String?;
  String? get replyToPreview => metadata['reply_to_preview'] as String?;
  bool get isForwarded => metadata['forwarded'] == true;
  String? get fileName => metadata['file_name'] as String?;
  int? get fileSize => (metadata['file_size'] as num?)?.toInt();
  int? get audioDurationMs => (metadata['duration_ms'] as num?)?.toInt();
  double? get latitude => (metadata['latitude'] as num?)?.toDouble();
  double? get longitude => (metadata['longitude'] as num?)?.toDouble();
  String? get locationLabel => metadata['location_label'] as String?;
  String? get contactName => metadata['contact_name'] as String?;
  String? get contactPhone => metadata['contact_phone'] as String?;
  String? get translatedText => metadata['translated_text'] as String?;
  String? get sourceLang => metadata['source_lang'] as String?;
  String? get targetLang => metadata['target_lang'] as String?;
  String? get translationProvider => metadata['translation_provider'] as String?;
  String? get transcript => metadata['transcript'] as String?;

  String get translatableSourceText =>
      type == MessageType.audio ? (transcript ?? content) : content;

  bool get hasTranslation {
    final t = translatedText?.trim() ?? '';
    return t.isNotEmpty && t != translatableSourceText.trim();
  }

  Map<String, List<String>> get reactions {
    final raw = metadata['reactions'];
    if (raw is! Map) return const <String, List<String>>{};
    final parsed = <String, List<String>>{};
    for (final entry in raw.entries) {
      final emoji = entry.key.toString();
      if (entry.value is List) {
        parsed[emoji] = (entry.value as List).map((e) => e.toString()).toList();
      }
    }
    return parsed;
  }

  String get previewText {
    switch (type) {
      case MessageType.image:
        return content.isNotEmpty ? '📷 $content' : '📷 Photo';
      case MessageType.audio:
        return '🎤 Voice message';
      case MessageType.file:
        return '📎 ${fileName ?? 'Document'}';
      case MessageType.location:
        return '📍 ${locationLabel ?? 'Location'}';
      case MessageType.contact:
        return '👤 ${contactName ?? 'Contact'}';
      case MessageType.text:
      case MessageType.system:
        return content;
    }
  }

  factory ChatMessage.fromSupabase(Map<String, dynamic> json) {
    final rawMeta = json['metadata'];
    final parsedMeta = rawMeta is Map<String, dynamic>
        ? Map<String, dynamic>.from(rawMeta)
        : rawMeta is Map
            ? Map<String, dynamic>.from(rawMeta)
            : <String, dynamic>{};

    return ChatMessage(
      id: (json['id'] as String?) ?? '',
      senderId: (json['sender_id'] as String?) ?? '',
      receiverId: (json['receiver_id'] as String?) ?? '',
      content: (json['content'] as String?) ?? '',
      type: MessageType.fromString(json['type'] as String?),
      status: MessageStatus.fromString(json['status'] as String?),
      mediaUrl: json['media_url'] as String?,
      metadata: parsedMeta,
      createdAt: DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  factory ChatMessage.fromDbRow(Map<String, dynamic> row) {
    Map<String, dynamic> decodedMeta = const <String, dynamic>{};
    final rawMeta = row['metadata_json'] as String?;
    if (rawMeta != null && rawMeta.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawMeta);
        if (decoded is Map) {
          decodedMeta = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }

    return ChatMessage(
      id: (row['id'] as String?) ?? '',
      senderId: (row['sender_id'] as String?) ?? '',
      receiverId: (row['receiver_id'] as String?) ?? '',
      content: (row['content'] as String?) ?? '',
      type: MessageType.fromString(row['type'] as String?),
      status: MessageStatus.fromString(row['status'] as String?),
      mediaUrl: row['media_url'] as String?,
      localPath: row['local_path'] as String?,
      metadata: decodedMeta,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (row['created_at'] as int?) ?? 0,
        isUtc: true,
      ),
      deletedForMe: ((row['deleted_for_me'] as int?) ?? 0) == 1,
    );
  }

  Map<String, dynamic> toSupabaseInsert({MessageStatus? overrideStatus}) {
    return {
      'id': id,
      'sender_id': senderId,
      'receiver_id': receiverId,
      'content': content,
      'type': type.value,
      'status': (overrideStatus ?? status).value,
      'media_url': mediaUrl,
      'metadata': metadata,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  ChatMessage copyWith({
    String? id,
    String? senderId,
    String? receiverId,
    String? content,
    MessageType? type,
    MessageStatus? status,
    String? mediaUrl,
    bool clearMediaUrl = false,
    String? localPath,
    bool clearLocalPath = false,
    Map<String, dynamic>? metadata,
    DateTime? createdAt,
    bool? deletedForMe,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      senderId: senderId ?? this.senderId,
      receiverId: receiverId ?? this.receiverId,
      content: content ?? this.content,
      type: type ?? this.type,
      status: status ?? this.status,
      mediaUrl: clearMediaUrl ? null : (mediaUrl ?? this.mediaUrl),
      localPath: clearLocalPath ? null : (localPath ?? this.localPath),
      metadata: metadata ?? this.metadata,
      createdAt: createdAt ?? this.createdAt,
      deletedForMe: deletedForMe ?? this.deletedForMe,
    );
  }
}
