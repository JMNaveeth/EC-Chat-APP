import 'dart:async';

import '../../data/call_signaling_service.dart';
import '../../data/push_notification_service.dart';
import '../../data/webrtc_call_service.dart';
import '../../domain/models/call_models.dart';

/// Helper functions keeping [ActiveCallController] concise and under 300 lines.
class CallSessionHelpers {
  const CallSessionHelpers._();

  static Future<void> dispatchOutgoingInvite({
    required CallSignalingService signaling,
    required PushNotificationService pushService,
    required CallScreenArgs args,
    required String callerId,
    required String callerName,
    required String? callerAvatarUrl,
    required String callerLanguage,
    required DateTime startedAt,
  }) async {
    final invite = IncomingCallInvite(
      callId: args.callId,
      callerId: callerId,
      callerName: callerName,
      callerAvatarUrl: callerAvatarUrl,
      callerLanguage: callerLanguage,
      callType: args.callType,
      createdAt: startedAt,
    );
    await signaling.sendSignal(
      targetUserId: args.peerId,
      type: CallSignalType.callUser,
      payload: invite.toPayload(),
    );
    unawaited(
      pushService.sendPush(
        recipientId: args.peerId,
        eventType: 'incoming_call',
        title: 'Incoming ${args.callType.value} call',
        body: '$callerName is calling…',
        data: {'call_id': args.callId, 'caller_id': callerId},
      ),
    );
  }

  static CallStatus resolveFinalStatus({
    required DateTime? answeredAt,
    required bool isOutgoing,
    required bool remoteEnded,
  }) {
    if (answeredAt != null) return CallStatus.completed;
    if (isOutgoing) {
      return remoteEnded ? CallStatus.rejected : CallStatus.cancelled;
    }
    return CallStatus.missed;
  }

  static CallHistoryRecord buildHistoryRecord({
    required CallScreenArgs args,
    required String userId,
    required CallStatus status,
    required DateTime startedAt,
    required DateTime? answeredAt,
    required int durationSeconds,
  }) {
    return CallHistoryRecord(
      id: args.callId,
      callerId: args.isOutgoing ? userId : args.peerId,
      calleeId: args.isOutgoing ? args.peerId : userId,
      peerId: args.peerId,
      peerName: args.peerName,
      peerAvatarUrl: args.peerAvatarUrl,
      peerLanguage: args.peerLanguage,
      callType: args.callType,
      status: status,
      startedAt: startedAt,
      answeredAt: answeredAt,
      endedAt: DateTime.now().toUtc(),
      durationSeconds: durationSeconds,
      isOutgoing: args.isOutgoing,
    );
  }

  static void handleSignalEvent({
    required CallSignalEvent event,
    required CallScreenArgs args,
    required WebRtcCallService webrtc,
    required CallSignalingService signaling,
    required void Function() onOngoing,
    required void Function(CallSubtitleEntry entry) onSubtitle,
    required Future<void> Function() onRemoteEnded,
  }) {
    final callId = event.payload['call_id'] as String?;
    if (callId != null && callId != args.callId) return;

    switch (event.type) {
      case CallSignalType.callAccepted:
        onOngoing();
        unawaited(() async {
          final offer = await webrtc.createOffer();
          await signaling.sendSignal(
            targetUserId: args.peerId,
            type: CallSignalType.webrtcOffer,
            payload: {'call_id': args.callId, 'offer': offer},
          );
        }());
      case CallSignalType.webrtcOffer:
        final offer = event.payload['offer'];
        if (offer is Map) {
          unawaited(() async {
            final answer = await webrtc.acceptOfferAndCreateAnswer(
              Map<String, dynamic>.from(offer),
            );
            onOngoing();
            await signaling.sendSignal(
              targetUserId: args.peerId,
              type: CallSignalType.webrtcAnswer,
              payload: {'call_id': args.callId, 'answer': answer},
            );
          }());
        }
      case CallSignalType.webrtcAnswer:
        final answer = event.payload['answer'];
        if (answer is Map) {
          onOngoing();
          unawaited(webrtc.setRemoteAnswer(Map<String, dynamic>.from(answer)));
        }
      case CallSignalType.webrtcIceCandidate:
        final cand = event.payload['candidate'];
        if (cand is Map) {
          unawaited(webrtc.addIceCandidate(Map<String, dynamic>.from(cand)));
        }
      case CallSignalType.receiveSubtitle:
        onSubtitle(
          CallSubtitleEntry.fromPayload(event.payload, viaDataChannel: false),
        );
      case CallSignalType.callEnded:
        unawaited(onRemoteEnded());
      case CallSignalType.callUser:
        break;
    }
  }
}
