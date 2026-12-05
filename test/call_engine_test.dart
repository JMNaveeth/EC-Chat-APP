import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ec_chat/features/calls/data/call_history_repository.dart';
import 'package:ec_chat/features/calls/data/call_signaling_service.dart';
import 'package:ec_chat/features/calls/data/webrtc_ice_config.dart';
import 'package:ec_chat/features/calls/domain/models/call_models.dart';
import 'package:ec_chat/features/calls/presentation/providers/incoming_call_guard_provider.dart';
import 'package:ec_chat/features/chats/data/local_chat_db.dart';

void main() {
  group('WebRTC ICE & Signaling config', () {
    test('buildRtcConfiguration includes STUN + OpenRelay fallback by default', () {
      final config = buildRtcConfiguration(
        turnUrl: '',
        turnUsername: '',
        turnCredential: '',
      );
      final servers = config['iceServers'] as List<Map<String, dynamic>>;
      final urls = servers.map((s) => s['urls'] as String).toList();

      expect(urls, contains('stun:stun.l.google.com:19302'));
      expect(urls, contains('stun:stun.cloudflare.com:3478'));
      expect(urls, contains('turn:openrelay.metered.ca:80'));
    });

    test('buildRtcConfiguration uses custom Cloudflare TURN when configured', () {
      final config = buildRtcConfiguration(
        turnUrl: 'turn:turn.cloudflare.com:3478',
        turnUsername: 'cf-user',
        turnCredential: 'cf-pass',
      );
      final servers = config['iceServers'] as List<Map<String, dynamic>>;
      final urls = servers.map((s) => s['urls'] as String).toList();

      expect(urls, contains('turn:turn.cloudflare.com:3478'));
      expect(urls, isNot(contains('turn:openrelay.metered.ca:80')));
    });

    test('userCallChannel formats calls:<uid>', () {
      expect(CallSignalingService.userCallChannel('user-42'), 'calls:user-42');
    });
  });

  group('Call models & Drift history', () {
    test('IncomingCallInvite and CallSubtitleEntry roundtrip payloads', () {
      final invite = IncomingCallInvite(
        callId: 'call-1',
        callerId: 'u-1',
        callerName: 'Arjun',
        callerLanguage: 'ta',
        callType: CallType.video,
        createdAt: DateTime.utc(2026, 12, 5, 1, 0),
      );
      final parsedInvite = IncomingCallInvite.fromPayload(invite.toPayload());
      expect(parsedInvite.callId, 'call-1');
      expect(parsedInvite.callType, CallType.video);
      expect(parsedInvite.callerLanguage, 'ta');

      final sub = CallSubtitleEntry(
        id: 'sub-1',
        senderId: 'u-1',
        originalText: 'வணக்கம்',
        translatedText: 'Hello',
        sourceLang: 'ta',
        targetLang: 'en',
        latencyMs: 120,
        sentAt: DateTime.utc(2026, 12, 5, 1, 1),
      );
      final parsedSub = CallSubtitleEntry.fromPayload(sub.toPayload());
      expect(parsedSub.translatedText, 'Hello');
      expect(parsedSub.latencyMs, 120);
      expect(parsedSub.viaDataChannel, isTrue);
    });

    test('CallHistoryRepository saves and loads records in Drift DB', () async {
      final db = LocalChatDb.inMemory();
      addTearDown(db.close);
      final repo = CallHistoryRepository(db: db);

      final record = CallHistoryRecord(
        id: 'call-db-1',
        callerId: 'u1',
        calleeId: 'u2',
        peerId: 'u2',
        peerName: 'Aiko',
        peerLanguage: 'ja',
        callType: CallType.audio,
        status: CallStatus.completed,
        startedAt: DateTime.utc(2026, 12, 5, 1, 10),
        durationSeconds: 95,
        isOutgoing: true,
      );
      await repo.saveCallRecord(record, isPreviewMode: true);

      final loaded = await repo.loadLocalCallHistory();
      expect(loaded.length, 1);
      expect(loaded.first.peerName, 'Aiko');
      expect(loaded.first.durationSeconds, 95);
    });
  });

  group('IncomingCallGuardNotifier', () {
    test('blocks duplicate incoming invites while dialog or call is active', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final guard = container.read(incomingCallGuardProvider.notifier);
      final first = IncomingCallInvite(
        callId: 'c1',
        callerId: 'u1',
        callerName: 'First',
        callerLanguage: 'ta',
        callType: CallType.video,
        createdAt: DateTime.now().toUtc(),
      );
      final duplicate = IncomingCallInvite(
        callId: 'c2',
        callerId: 'u2',
        callerName: 'Duplicate',
        callerLanguage: 'en',
        callType: CallType.audio,
        createdAt: DateTime.now().toUtc(),
      );

      expect(guard.receiveInvite(first), isTrue);
      expect(guard.receiveInvite(duplicate), isFalse);
      expect(
        container.read(incomingCallGuardProvider).pendingInvite?.callId,
        'c1',
      );

      guard.clearInvite();
      guard.setActiveCallId('c1');
      expect(guard.receiveInvite(duplicate), isFalse);
    });
  });
}
