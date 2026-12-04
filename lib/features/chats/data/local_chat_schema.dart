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
}
