import 'package:drift/drift.dart';

/// Creates the SQLite tables and indexes for [LocalChatDb].
Future<void> createLocalChatSchema(GeneratedDatabase db) async {
  await db.customStatement('''
    CREATE TABLE IF NOT EXISTS cached_messages (
      id TEXT PRIMARY KEY,
      sender_id TEXT NOT NULL,
      receiver_id TEXT NOT NULL,
      content TEXT NOT NULL,
      type TEXT NOT NULL,
      status TEXT NOT NULL,
      media_url TEXT,
      local_path TEXT,
      metadata_json TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      deleted_for_me INTEGER NOT NULL DEFAULT 0
    )
  ''');
  await db.customStatement('''
    CREATE INDEX IF NOT EXISTS idx_local_messages_pair
    ON cached_messages (sender_id, receiver_id, created_at DESC)
  ''');
  await db.customStatement('''
    CREATE TABLE IF NOT EXISTS cached_conversations (
      peer_id TEXT PRIMARY KEY,
      peer_profile_id TEXT NOT NULL,
      peer_name TEXT NOT NULL,
      peer_avatar_url TEXT,
      peer_language TEXT NOT NULL,
      peer_is_online INTEGER NOT NULL DEFAULT 0,
      peer_last_seen INTEGER,
      last_message_id TEXT,
      last_message_text TEXT NOT NULL,
      last_message_type TEXT NOT NULL,
      last_message_status TEXT NOT NULL,
      last_message_sender_id TEXT,
      last_message_at INTEGER NOT NULL,
      unread_count INTEGER NOT NULL DEFAULT 0
    )
  ''');
  await db.customStatement('''
    CREATE TABLE IF NOT EXISTS outbox_queue (
      message_id TEXT PRIMARY KEY,
      sender_id TEXT NOT NULL,
      receiver_id TEXT NOT NULL,
      content TEXT NOT NULL,
      type TEXT NOT NULL,
      media_url TEXT,
      local_path TEXT,
      metadata_json TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      retry_count INTEGER NOT NULL DEFAULT 0,
      last_error TEXT
    )
  ''');
  await db.customStatement('''
    CREATE TABLE IF NOT EXISTS cached_call_history (
      id TEXT PRIMARY KEY,
      caller_id TEXT NOT NULL,
      callee_id TEXT NOT NULL,
      peer_id TEXT NOT NULL,
      peer_name TEXT NOT NULL,
      peer_avatar_url TEXT,
      peer_language TEXT NOT NULL,
      call_type TEXT NOT NULL,
      status TEXT NOT NULL,
      started_at INTEGER NOT NULL,
      answered_at INTEGER,
      ended_at INTEGER,
      duration_seconds INTEGER NOT NULL DEFAULT 0,
      is_outgoing INTEGER NOT NULL DEFAULT 0
    )
  ''');
  await db.customStatement('''
    CREATE TABLE IF NOT EXISTS cached_groups (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      description TEXT NOT NULL DEFAULT '',
      avatar_url TEXT,
      created_by TEXT NOT NULL,
      members_json TEXT NOT NULL DEFAULT '[]',
      last_message_text TEXT NOT NULL DEFAULT '',
      last_message_sender_name TEXT,
      last_message_at INTEGER NOT NULL,
      unread_count INTEGER NOT NULL DEFAULT 0
    )
  ''');
  await db.customStatement('''
    CREATE TABLE IF NOT EXISTS cached_group_messages (
      id TEXT PRIMARY KEY,
      group_id TEXT NOT NULL,
      sender_id TEXT NOT NULL,
      sender_name TEXT NOT NULL,
      sender_language TEXT NOT NULL DEFAULT 'en',
      content TEXT NOT NULL,
      type TEXT NOT NULL DEFAULT 'text',
      media_url TEXT,
      metadata_json TEXT NOT NULL DEFAULT '{}',
      created_at INTEGER NOT NULL
    )
  ''');
  await db.customStatement('''
    CREATE INDEX IF NOT EXISTS idx_local_group_messages
    ON cached_group_messages (group_id, created_at DESC)
  ''');
}
