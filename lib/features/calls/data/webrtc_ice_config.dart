import '../../../core/config/env_config.dart';

/// Builds ICE configuration with Google/Cloudflare STUN + env-configured
/// Cloudflare Calls TURN (or OpenRelay fallback).
Map<String, dynamic> buildRtcConfiguration({
  String? turnUrl,
  String? turnUsername,
  String? turnCredential,
}) {
  final resolvedTurnUrl = (turnUrl ?? EnvConfig.turnUrl).trim();
  final resolvedUsername = (turnUsername ?? EnvConfig.turnUsername).trim();
  final resolvedCredential =
      (turnCredential ?? EnvConfig.turnCredential).trim();

  final iceServers = <Map<String, dynamic>>[
    {'urls': 'stun:stun.l.google.com:19302'},
    {'urls': 'stun:stun1.l.google.com:19302'},
    {'urls': 'stun:stun.cloudflare.com:3478'},
  ];

  final hasCustomTurn = resolvedTurnUrl.isNotEmpty &&
      resolvedUsername.isNotEmpty &&
      resolvedCredential.isNotEmpty;

  if (hasCustomTurn) {
    iceServers.add({
      'urls': resolvedTurnUrl,
      'username': resolvedUsername,
      'credential': resolvedCredential,
    });
  } else {
    // Public OpenRelay TURN fallback for dev/testing behind symmetric NAT.
    iceServers.addAll([
      {
        'urls': 'turn:openrelay.metered.ca:80',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
      {
        'urls': 'turn:openrelay.metered.ca:443?transport=tcp',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
    ]);
  }

  return {
    'iceServers': iceServers,
    'sdpSemantics': 'unified-plan',
  };
}
