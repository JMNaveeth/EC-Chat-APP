import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env_config.dart';

/// Broadcast events exchanged on `calls:<userId>` channels.
enum CallSignalType {
  callUser('call_user'),
  callAccepted('call_accepted'),
  callEnded('call_ended'),
  webrtcOffer('webrtc_offer'),
  webrtcAnswer('webrtc_answer'),
  webrtcIceCandidate('webrtc_ice_candidate'),
  receiveSubtitle('receive_subtitle');

  const CallSignalType(this.event);
  final String event;
}

/// Incoming call signaling event emitted by [CallSignalingService].
class CallSignalEvent {
  const CallSignalEvent({
    required this.type,
    required this.payload,
  });

  final CallSignalType type;
  final Map<String, dynamic> payload;
}

/// ₹0 serverless WebRTC signaling over Supabase Realtime Broadcast (`calls:<uid>`).
class CallSignalingService {
  CallSignalingService([this.injectedClient]);

  final SupabaseClient? injectedClient;

  final StreamController<CallSignalEvent> _eventsController =
      StreamController<CallSignalEvent>.broadcast();
  RealtimeChannel? _userChannel;
  String? _subscribedUserId;

  static String userCallChannel(String userId) => 'calls:$userId';

  Stream<CallSignalEvent> get events => _eventsController.stream;

  SupabaseClient? get _client {
    if (injectedClient != null) return injectedClient;
    if (!EnvConfig.isSupabaseConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Subscribes to `calls:<currentUserId>` once for all 7 call signaling events.
  Future<void> listenForUser(String currentUserId) async {
    final client = _client;
    if (client == null || currentUserId.isEmpty) return;
    if (_subscribedUserId == currentUserId && _userChannel != null) return;

    await stopListening();
    _subscribedUserId = currentUserId;

    var channel = client.channel(userCallChannel(currentUserId));
    for (final signalType in CallSignalType.values) {
      channel = channel.onBroadcast(
        event: signalType.event,
        callback: (payload) {
          if (!_eventsController.isClosed) {
            _eventsController.add(
              CallSignalEvent(type: signalType, payload: payload),
            );
          }
        },
      );
    }
    _userChannel = channel.subscribe();
  }

  Future<void> stopListening() async {
    final client = _client;
    final channel = _userChannel;
    _userChannel = null;
    _subscribedUserId = null;
    if (client != null && channel != null) {
      try {
        await client.removeChannel(channel);
      } catch (_) {}
    }
  }

  /// Broadcasts a signaling payload to `calls:<targetUserId>`.
  Future<void> sendSignal({
    required String targetUserId,
    required CallSignalType type,
    required Map<String, dynamic> payload,
  }) async {
    final client = _client;
    if (client == null || targetUserId.isEmpty) return;

    try {
      final channel = client.channel(userCallChannel(targetUserId));
      await channel.sendBroadcastMessage(
        event: type.event,
        payload: payload,
      );
    } catch (_) {
      // Signaling errors must never crash active call teardown or UI.
    }
  }

  Future<void> dispose() async {
    await stopListening();
    await _eventsController.close();
  }
}

final callSignalingServiceProvider = Provider<CallSignalingService>((ref) {
  final service = CallSignalingService();
  ref.onDispose(() {
    unawaited(service.dispose());
  });
  return service;
});
