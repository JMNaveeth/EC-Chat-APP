import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Builds and manages `typing:<sortedPair>` broadcast channels with 1.5s throttle
/// and 4s auto-clear.
class TypingChannelService {
  const TypingChannelService._();

  static const Duration throttleInterval = Duration(milliseconds: 1500);
  static const Duration autoClearDelay = Duration(seconds: 4);

  /// Deterministic sorted broadcast topic for a pair of users.
  static String typingTopic(String userA, String userB) {
    final pair = [userA, userB]..sort();
    return 'typing:${pair[0]}_${pair[1]}';
  }

  static TypingSession startSession({
    required SupabaseClient client,
    required String currentUserId,
    required String peerId,
    required void Function(bool isTyping) onPeerTypingChanged,
  }) {
    final topic = typingTopic(currentUserId, peerId);
    final channel = client.channel(topic);
    final session = TypingSession._(
      client,
      channel,
      currentUserId,
      peerId,
      onPeerTypingChanged,
    );
    session._init();
    return session;
  }
}

/// Active typing broadcast session for one 1:1 chat room.
class TypingSession {
  TypingSession._(
    this._client,
    this._channel,
    this._currentUserId,
    this._peerId,
    this._onPeerTypingChanged,
  );

  final SupabaseClient _client;
  final RealtimeChannel _channel;
  final String _currentUserId;
  final String _peerId;
  final void Function(bool isTyping) _onPeerTypingChanged;

  DateTime? _lastSentAt;
  Timer? _autoClearTimer;
  bool _disposed = false;

  void _init() {
    _channel
        .onBroadcast(
          event: 'typing',
          callback: (payload) {
            if (_disposed) return;
            final sender = payload['sender_id'] as String?;
            if (sender != _peerId) return;
            _onPeerTypingChanged(true);
            _autoClearTimer?.cancel();
            _autoClearTimer = Timer(
              TypingChannelService.autoClearDelay,
              () {
                if (!_disposed) _onPeerTypingChanged(false);
              },
            );
          },
        )
        .subscribe();
  }

  /// Sends a typing ping throttled to once every 1.5 seconds.
  void notifyTyping() {
    if (_disposed) return;
    final now = DateTime.now();
    if (_lastSentAt != null &&
        now.difference(_lastSentAt!) < TypingChannelService.throttleInterval) {
      return;
    }
    _lastSentAt = now;
    unawaited(
      _channel.sendBroadcastMessage(
        event: 'typing',
        payload: {'sender_id': _currentUserId},
      ),
    );
  }

  Future<void> dispose() async {
    _disposed = true;
    _autoClearTimer?.cancel();
    await _client.removeChannel(_channel);
  }
}
