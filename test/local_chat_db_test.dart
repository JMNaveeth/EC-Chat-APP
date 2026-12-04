import 'package:flutter_test/flutter_test.dart';

import 'package:ec_chat/features/chats/data/local_chat_db.dart';
import 'package:ec_chat/features/chats/domain/models/chat_conversation.dart';
import 'package:ec_chat/features/chats/domain/models/chat_message.dart';

void main() {
  late LocalChatDb db;

  setUp(() {
    db = LocalChatDb.inMemory();
  });

  tearDown(() async {
    await db.close();
  });

  test('caches messages and never downgrades delivered/read status', () async {
    final msg = ChatMessage(
      id: 'm1',
      senderId: 'u1',
      receiverId: 'u2',
      content: 'Hello',
      type: MessageType.text,
      status: MessageStatus.read,
      createdAt: DateTime.utc(2026, 12, 4, 10, 0),
    );
    await db.upsertMessage(msg);

    // Attempt stale overwrite back to sent.
    await db.upsertMessage(msg.copyWith(status: MessageStatus.sent));
    await db.updateMessageStatus('m1', MessageStatus.sending);

    final loaded = await db.getMessagesForPair('u1', 'u2');
    expect(loaded.length, 1);
    expect(loaded.first.status, MessageStatus.read);
  });

  test('caches conversations and resets unread counts', () async {
    final convo = ChatConversation(
      peerId: 'u2',
      peerProfileId: 'EC-ABCD1234',
      peerName: 'Arjun',
      peerLanguage: 'ta',
      peerIsOnline: true,
      lastMessageId: 'm1',
      lastMessageText: 'வணக்கம்',
      lastMessageType: MessageType.text,
      lastMessageStatus: MessageStatus.delivered,
      lastMessageSenderId: 'u2',
      lastMessageAt: DateTime.utc(2026, 12, 4, 12, 0),
      unreadCount: 3,
    );
    await db.upsertConversation(convo);

    var convos = await db.getConversations();
    expect(convos.length, 1);
    expect(convos.first.unreadCount, 3);

    await db.resetUnreadCount('u2');
    convos = await db.getConversations();
    expect(convos.first.unreadCount, 0);
  });

  test('queues outbox items, tracks retries, and removes on flush', () async {
    final pending = ChatMessage(
      id: 'out-1',
      senderId: 'u1',
      receiverId: 'u2',
      content: 'Offline message',
      type: MessageType.text,
      status: MessageStatus.sending,
      createdAt: DateTime.utc(2026, 12, 4, 12, 5),
    );

    await db.upsertMessage(pending);
    await db.enqueueOutbox(pending);
    await db.recordOutboxRetry('out-1', 'SocketException');

    final outbox = await db.getOutboxItems();
    expect(outbox.length, 1);
    expect(outbox.first.retryCount, 1);
    expect(outbox.first.lastError, 'SocketException');

    await db.updateMessageStatus('out-1', MessageStatus.sent);
    await db.removeOutboxItem('out-1');

    expect(await db.getOutboxItems(), isEmpty);
    final msgs = await db.getMessagesForPair('u1', 'u2');
    expect(msgs.single.status, MessageStatus.sent);
  });

  test('markDeletedForMe hides message from local pair query', () async {
    final msg = ChatMessage(
      id: 'm-del',
      senderId: 'u1',
      receiverId: 'u2',
      content: 'Delete me locally',
      type: MessageType.text,
      status: MessageStatus.sent,
      createdAt: DateTime.utc(2026, 12, 4, 13, 0),
    );
    await db.upsertMessage(msg);
    expect((await db.getMessagesForPair('u1', 'u2')).length, 1);

    await db.markDeletedForMe('m-del');
    expect(await db.getMessagesForPair('u1', 'u2'), isEmpty);
  });
}
