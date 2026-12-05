import '../../../auth/domain/models/user_profile.dart';

/// Supported WebRTC call media types.
enum CallType {
  audio('audio'),
  video('video');

  const CallType(this.value);
  final String value;

  static CallType fromString(String? raw) {
    return raw?.trim().toLowerCase() == 'audio'
        ? CallType.audio
        : CallType.video;
  }
}

/// Lifecycle statuses persisted in `public.call_history` and local Drift cache.
enum CallStatus {
  ringing('ringing'),
  ongoing('ongoing'),
  completed('completed'),
  missed('missed'),
  rejected('rejected'),
  failed('failed'),
  cancelled('cancelled');

  const CallStatus(this.value);
  final String value;

  static CallStatus fromString(String? raw) {
    final normalized = (raw ?? 'completed').trim().toLowerCase();
    for (final s in values) {
      if (s.value == normalized) return s;
    }
    return CallStatus.completed;
  }
}

/// Immutable call log entry shared between Supabase and Drift SQLite.
class CallHistoryRecord {
  const CallHistoryRecord({
    required this.id,
    required this.callerId,
    required this.calleeId,
    required this.peerId,
    required this.peerName,
    required this.peerLanguage,
    required this.callType,
    required this.status,
    required this.startedAt,
    required this.isOutgoing,
    this.peerAvatarUrl,
    this.answeredAt,
    this.endedAt,
    this.durationSeconds = 0,
  });

  final String id;
  final String callerId;
  final String calleeId;
  final String peerId;
  final String peerName;
  final String? peerAvatarUrl;
  final String peerLanguage;
  final CallType callType;
  final CallStatus status;
  final DateTime startedAt;
  final DateTime? answeredAt;
  final DateTime? endedAt;
  final int durationSeconds;
  final bool isOutgoing;

  factory CallHistoryRecord.fromSupabase(
    Map<String, dynamic> json, {
    required String currentUserId,
    UserProfile? peerProfile,
  }) {
    final callerId = (json['caller_id'] as String?) ?? '';
    final calleeId = (json['callee_id'] as String?) ?? '';
    final isOutgoing = callerId == currentUserId;
    final peerId = isOutgoing ? calleeId : callerId;

    return CallHistoryRecord(
      id: (json['id'] as String?) ?? '',
      callerId: callerId,
      calleeId: calleeId,
      peerId: peerId,
      peerName: (peerProfile?.name.isNotEmpty ?? false)
          ? peerProfile!.name
          : (peerProfile?.profileId ?? 'EC User'),
      peerAvatarUrl: peerProfile?.profileImageUrl,
      peerLanguage: peerProfile?.preferredLanguage ?? 'en',
      callType: CallType.fromString(json['call_type'] as String?),
      status: CallStatus.fromString(json['status'] as String?),
      startedAt: DateTime.tryParse((json['started_at'] as String?) ?? '') ??
          DateTime.now().toUtc(),
      answeredAt: DateTime.tryParse((json['answered_at'] as String?) ?? ''),
      endedAt: DateTime.tryParse((json['ended_at'] as String?) ?? ''),
      durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 0,
      isOutgoing: isOutgoing,
    );
  }

  factory CallHistoryRecord.fromDbRow(Map<String, dynamic> row) {
    final answeredMs = row['answered_at'] as int?;
    final endedMs = row['ended_at'] as int?;
    return CallHistoryRecord(
      id: (row['id'] as String?) ?? '',
      callerId: (row['caller_id'] as String?) ?? '',
      calleeId: (row['callee_id'] as String?) ?? '',
      peerId: (row['peer_id'] as String?) ?? '',
      peerName: (row['peer_name'] as String?) ?? 'EC User',
      peerAvatarUrl: row['peer_avatar_url'] as String?,
      peerLanguage: (row['peer_language'] as String?) ?? 'en',
      callType: CallType.fromString(row['call_type'] as String?),
      status: CallStatus.fromString(row['status'] as String?),
      startedAt: DateTime.fromMillisecondsSinceEpoch(
        (row['started_at'] as int?) ?? 0,
        isUtc: true,
      ),
      answeredAt: answeredMs != null
          ? DateTime.fromMillisecondsSinceEpoch(answeredMs, isUtc: true)
          : null,
      endedAt: endedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(endedMs, isUtc: true)
          : null,
      durationSeconds: (row['duration_seconds'] as int?) ?? 0,
      isOutgoing: ((row['is_outgoing'] as int?) ?? 0) == 1,
    );
  }

  Map<String, dynamic> toSupabaseInsert() {
    return {
      'id': id,
      'caller_id': callerId,
      'callee_id': calleeId,
      'call_type': callType.value,
      'status': status.value,
      'started_at': startedAt.toUtc().toIso8601String(),
      'answered_at': answeredAt?.toUtc().toIso8601String(),
      'ended_at': endedAt?.toUtc().toIso8601String(),
      'duration_seconds': durationSeconds,
    };
  }
}

/// Signal payload sent over `calls:<targetUid>` when initiating a call.
class IncomingCallInvite {
  const IncomingCallInvite({
    required this.callId,
    required this.callerId,
    required this.callerName,
    required this.callerLanguage,
    required this.callType,
    required this.createdAt,
    this.callerAvatarUrl,
  });

  final String callId;
  final String callerId;
  final String callerName;
  final String? callerAvatarUrl;
  final String callerLanguage;
  final CallType callType;
  final DateTime createdAt;

  factory IncomingCallInvite.fromPayload(Map<String, dynamic> payload) {
    return IncomingCallInvite(
      callId: (payload['call_id'] as String?) ?? '',
      callerId: (payload['caller_id'] as String?) ?? '',
      callerName: (payload['caller_name'] as String?) ?? 'EC User',
      callerAvatarUrl: payload['caller_avatar_url'] as String?,
      callerLanguage: (payload['caller_language'] as String?) ?? 'en',
      callType: CallType.fromString(payload['call_type'] as String?),
      createdAt: DateTime.tryParse((payload['created_at'] as String?) ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toPayload() => {
        'call_id': callId,
        'caller_id': callerId,
        'caller_name': callerName,
        'caller_avatar_url': callerAvatarUrl,
        'caller_language': callerLanguage,
        'call_type': callType.value,
        'created_at': createdAt.toUtc().toIso8601String(),
      };
}

/// Real-time bilingual subtitle item sent over WebRTC DataChannel or Broadcast.
class CallSubtitleEntry {
  const CallSubtitleEntry({
    required this.id,
    required this.senderId,
    required this.originalText,
    required this.translatedText,
    required this.sourceLang,
    required this.targetLang,
    required this.latencyMs,
    required this.sentAt,
    this.viaDataChannel = true,
  });

  final String id;
  final String senderId;
  final String originalText;
  final String translatedText;
  final String sourceLang;
  final String targetLang;
  final int latencyMs;
  final DateTime sentAt;
  final bool viaDataChannel;

  factory CallSubtitleEntry.fromPayload(
    Map<String, dynamic> json, {
    bool viaDataChannel = true,
  }) {
    return CallSubtitleEntry(
      id: (json['id'] as String?) ?? '',
      senderId: (json['sender_id'] as String?) ?? '',
      originalText: (json['original_text'] as String?) ?? '',
      translatedText: (json['translated_text'] as String?) ?? '',
      sourceLang: (json['source_lang'] as String?) ?? 'auto',
      targetLang: (json['target_lang'] as String?) ?? 'en',
      latencyMs: (json['latency_ms'] as num?)?.toInt() ?? 0,
      sentAt: DateTime.tryParse((json['sent_at'] as String?) ?? '') ??
          DateTime.now().toUtc(),
      viaDataChannel: viaDataChannel,
    );
  }

  Map<String, dynamic> toPayload() => {
        'id': id,
        'sender_id': senderId,
        'original_text': originalText,
        'translated_text': translatedText,
        'source_lang': sourceLang,
        'target_lang': targetLang,
        'latency_ms': latencyMs,
        'sent_at': sentAt.toUtc().toIso8601String(),
      };

  CallSubtitleEntry copyWith({bool? viaDataChannel}) {
    return CallSubtitleEntry(
      id: id,
      senderId: senderId,
      originalText: originalText,
      translatedText: translatedText,
      sourceLang: sourceLang,
      targetLang: targetLang,
      latencyMs: latencyMs,
      sentAt: sentAt,
      viaDataChannel: viaDataChannel ?? this.viaDataChannel,
    );
  }
}

/// Navigation arguments passed to [CallScreen].
class CallScreenArgs {
  const CallScreenArgs({
    required this.callId,
    required this.peerId,
    required this.peerName,
    required this.peerLanguage,
    required this.callType,
    required this.isOutgoing,
    this.peerAvatarUrl,
    this.incomingInvite,
  });

  final String callId;
  final String peerId;
  final String peerName;
  final String? peerAvatarUrl;
  final String peerLanguage;
  final CallType callType;
  final bool isOutgoing;
  final IncomingCallInvite? incomingInvite;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CallScreenArgs && callId == other.callId;

  @override
  int get hashCode => callId.hashCode;
}
