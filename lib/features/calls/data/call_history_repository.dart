import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env_config.dart';
import '../../auth/domain/models/user_profile.dart';
import '../../chats/data/local_chat_db.dart';
import '../domain/models/call_models.dart';

/// Persists and syncs call history between local Drift SQLite and Supabase.
class CallHistoryRepository {
  CallHistoryRepository({
    required this.db,
    this.injectedClient,
  });

  final LocalChatDb db;
  final SupabaseClient? injectedClient;

  SupabaseClient? get _client {
    if (injectedClient != null) return injectedClient;
    if (!EnvConfig.isSupabaseConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<List<CallHistoryRecord>> loadLocalCallHistory() async {
    final rows = await db.customSelect(
      'SELECT * FROM cached_call_history ORDER BY started_at DESC LIMIT 100',
    ).get();
    return rows.map((r) => CallHistoryRecord.fromDbRow(r.data)).toList();
  }

  Future<void> upsertLocalRecord(CallHistoryRecord record) async {
    await db.customInsert(
      '''
      INSERT INTO cached_call_history (
        id, caller_id, callee_id, peer_id, peer_name, peer_avatar_url,
        peer_language, call_type, status, started_at, answered_at, ended_at,
        duration_seconds, is_outgoing
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        status = excluded.status,
        answered_at = excluded.answered_at,
        ended_at = excluded.ended_at,
        duration_seconds = excluded.duration_seconds
      ''',
      variables: [
        Variable.withString(record.id),
        Variable.withString(record.callerId),
        Variable.withString(record.calleeId),
        Variable.withString(record.peerId),
        Variable.withString(record.peerName),
        Variable(record.peerAvatarUrl),
        Variable.withString(record.peerLanguage),
        Variable.withString(record.callType.value),
        Variable.withString(record.status.value),
        Variable.withInt(record.startedAt.toUtc().millisecondsSinceEpoch),
        Variable(record.answeredAt?.toUtc().millisecondsSinceEpoch),
        Variable(record.endedAt?.toUtc().millisecondsSinceEpoch),
        Variable.withInt(record.durationSeconds),
        Variable.withInt(record.isOutgoing ? 1 : 0),
      ],
    );
  }

  Future<void> saveCallRecord(
    CallHistoryRecord record, {
    bool isPreviewMode = false,
  }) async {
    await upsertLocalRecord(record);
    final client = _client;
    if (isPreviewMode || client == null) return;
    try {
      await client
          .from('call_history')
          .upsert(record.toSupabaseInsert(), onConflict: 'id');
    } catch (_) {
      // Local record remains cached even if remote persistence fails offline.
    }
  }

  Future<List<CallHistoryRecord>> syncCallHistory(String currentUserId) async {
    final client = _client;
    if (client == null) return loadLocalCallHistory();

    try {
      final rows = await client
          .from('call_history')
          .select()
          .or('caller_id.eq.$currentUserId,callee_id.eq.$currentUserId')
          .order('started_at', ascending: false)
          .limit(80);

      if (rows.isEmpty) return await loadLocalCallHistory();

      final peerIds = <String>{};
      for (final row in rows) {
        final callerId = row['caller_id'] as String?;
        final calleeId = row['callee_id'] as String?;
        final peerId = callerId == currentUserId ? calleeId : callerId;
        if (peerId != null && peerId.isNotEmpty) peerIds.add(peerId);
      }

      final profilesById = <String, UserProfile>{};
      if (peerIds.isNotEmpty) {
        final profileRows = await client
            .from('profiles')
            .select()
            .inFilter('id', peerIds.toList());
        for (final p in profileRows) {
          final profile = UserProfile.fromJson(p);
          profilesById[profile.id] = profile;
        }
      }

      await db.transaction(() async {
        for (final row in rows) {
          final callerId = (row['caller_id'] as String?) ?? '';
          final calleeId = (row['callee_id'] as String?) ?? '';
          final peerId = callerId == currentUserId ? calleeId : callerId;
          final record = CallHistoryRecord.fromSupabase(
            row,
            currentUserId: currentUserId,
            peerProfile: profilesById[peerId],
          );
          await upsertLocalRecord(record);
        }
      });
    } catch (_) {
      // Fallback gracefully to cached local history.
    }
    return loadLocalCallHistory();
  }
}

final callHistoryRepositoryProvider = Provider<CallHistoryRepository>((ref) {
  return CallHistoryRepository(db: ref.watch(localChatDbProvider));
});
