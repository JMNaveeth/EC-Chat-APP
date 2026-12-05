import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env_config.dart';
import '../domain/models/call_models.dart';

/// Optional native CallKit / ConnectionService bridge hook.
/// Replace method bodies once `flutter_callkit_incoming` and Firebase config are wired.
class CallKitHookBridge {
  const CallKitHookBridge();

  Future<void> showIncomingCall(IncomingCallInvite invite) async {
    if (kDebugMode) {
      debugPrint(
        '[CallKitHook] Incoming ${invite.callType.value} call from ${invite.callerName}',
      );
    }
  }

  Future<void> endCall(String callId) async {
    if (kDebugMode) {
      debugPrint('[CallKitHook] End call $callId');
    }
  }
}

/// Guarded Push Notification & Edge Function trigger service.
/// Remains a safe no-op when `firebase_options` or Supabase is unconfigured.
class PushNotificationService {
  PushNotificationService({
    this.injectedClient,
    this.callKitBridge = const CallKitHookBridge(),
  });

  final SupabaseClient? injectedClient;
  final CallKitHookBridge callKitBridge;

  bool get isFirebaseConfigured => false;

  SupabaseClient? get _client {
    if (injectedClient != null) return injectedClient;
    if (!EnvConfig.isSupabaseConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<void> initialize() async {
    if (!isFirebaseConfigured) {
      return;
    }
  }

  /// Registers or updates an FCM device token in `public.fcm_tokens`.
  Future<void> registerFcmToken({
    required String userId,
    required String token,
    String platform = 'android',
    String? deviceId,
  }) async {
    final client = _client;
    if (client == null || userId.isEmpty || token.isEmpty) return;
    try {
      await client.from('fcm_tokens').upsert(
        {
          'user_id': userId,
          'token': token,
          'platform': platform,
          'device_id': deviceId,
        },
        onConflict: 'user_id,token',
      );
    } catch (_) {}
  }

  /// Invokes the Supabase `send-push` Edge Function for `incoming_call` or `new_message`.
  Future<void> sendPush({
    required String recipientId,
    required String eventType,
    required String title,
    required String body,
    Map<String, String> data = const <String, String>{},
  }) async {
    final client = _client;
    if (client == null || recipientId.isEmpty) return;
    try {
      await client.functions.invoke(
        'send-push',
        body: {
          'recipient_id': recipientId,
          'event_type': eventType,
          'title': title,
          'body': body,
          'data': data,
        },
      );
    } catch (_) {
      // Push failures must never block real-time call signaling or messaging.
    }
  }

  Future<void> showIncomingCallKit(IncomingCallInvite invite) =>
      callKitBridge.showIncomingCall(invite);

  Future<void> endCallKit(String callId) => callKitBridge.endCall(callId);
}

final pushNotificationServiceProvider = Provider<PushNotificationService>(
  (ref) => PushNotificationService(),
);
