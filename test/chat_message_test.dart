import 'package:flutter_test/flutter_test.dart';

import 'package:ec_chat/features/chats/data/chat_repository.dart';
import 'package:ec_chat/features/chats/data/local_chat_db.dart';
import 'package:ec_chat/features/chats/data/media_upload_service.dart';
import 'package:ec_chat/features/chats/data/typing_channel_service.dart';
import 'package:ec_chat/features/chats/domain/models/chat_message.dart';

void main() {
  group('ChatMessage & MessageStatus', () {
    test('preserves highest status without downgrading delivered/read', () {
      expect(
        MessageStatus.preserveHighest(MessageStatus.read, MessageStatus.sent),
        MessageStatus.read,
      );
      expect(
        MessageStatus.preserveHighest(
          MessageStatus.delivered,
          MessageStatus.sending,
        ),
        MessageStatus.delivered,
      );
      expect(
        MessageStatus.preserveHighest(
          MessageStatus.sent,
          MessageStatus.delivered,
        ),
        MessageStatus.delivered,
      );
    });

    test('roundtrips Supabase JSON and DB row including metadata', () {
      final now = DateTime.utc(2026, 12, 4, 15, 30);
      final original = ChatMessage(
        id: 'msg-101',
        senderId: 'user-a',
        receiverId: 'user-b',
        content: 'Location share',
        type: MessageType.location,
        status: MessageStatus.delivered,
        mediaUrl: 'https://example.com/map.png',
        metadata: {
          'latitude': 13.0827,
          'longitude': 80.2707,
          'location_label': 'Chennai, TN',
          'reply_to_id': 'msg-100',
          'reply_to_sender_name': 'Arjun',
          'reply_to_preview': 'Where are you?',
          'reactions': {
            '❤️': ['user-b'],
          },
        },
        createdAt: now,
      );

      final supabaseJson = original.toSupabaseInsert();
      final fromSupabase = ChatMessage.fromSupabase(supabaseJson);

      expect(fromSupabase.id, 'msg-101');
      expect(fromSupabase.type, MessageType.location);
      expect(fromSupabase.status, MessageStatus.delivered);
      expect(fromSupabase.latitude, 13.0827);
      expect(fromSupabase.longitude, 80.2707);
      expect(fromSupabase.locationLabel, 'Chennai, TN');
      expect(fromSupabase.replyToId, 'msg-100');
      expect(fromSupabase.reactions['❤️'], ['user-b']);
    });

    test('builds deterministic sorted typing topic', () {
      expect(
        TypingChannelService.typingTopic('user-z', 'user-a'),
        TypingChannelService.typingTopic('user-a', 'user-z'),
      );
      expect(
        TypingChannelService.typingTopic('user-b', 'user-a'),
        'typing:user-a_user-b',
      );
    });

    test('deleteForEveryone rejects non-sender ownership', () async {
      final db = LocalChatDb.inMemory();
      addTearDown(db.close);
      final repo = ChatRepository(
        db: db,
        mediaService: MediaUploadService(),
      );
      final peerMessage = ChatMessage(
        id: 'msg-202',
        senderId: 'peer-1',
        receiverId: 'me-1',
        content: 'Not mine',
        type: MessageType.text,
        status: MessageStatus.delivered,
        createdAt: DateTime.now().toUtc(),
      );

      await expectLater(
        () => repo.deleteForEveryone(
          message: peerMessage,
          currentUserId: 'me-1',
          isPreviewMode: true,
        ),
        throwsA(isA<ChatFailure>()),
      );
    });
  });
}
