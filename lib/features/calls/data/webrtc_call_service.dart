import 'dart:async';
import 'dart:convert';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../../core/utils/runtime_permissions.dart';
import '../domain/models/call_models.dart';
import 'webrtc_ice_config.dart';

/// Manages WebRTC peer connection, local/remote renderers, ICE candidates,
/// and the ordered `subtitles` P2P [RTCDataChannel].
class WebRtcCallService {
  WebRtcCallService({
    required this.onIceCandidate,
    required this.onRemoteStream,
    required this.onDataChannelStateChanged,
    required this.onSubtitleReceived,
  });

  final void Function(Map<String, dynamic> candidate) onIceCandidate;
  final void Function(bool hasVideo) onRemoteStream;
  final void Function(bool isOpen) onDataChannelStateChanged;
  final void Function(CallSubtitleEntry entry) onSubtitleReceived;

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  RTCDataChannel? _subtitleChannel;

  final List<RTCIceCandidate> _pendingCandidates = [];
  bool _hasRemoteDescription = false;
  bool _renderersInitialized = false;
  bool _disposed = false;

  Future<void> initRenderers() async {
    if (_renderersInitialized) return;
    await localRenderer.initialize();
    await remoteRenderer.initialize();
    _renderersInitialized = true;
  }

  Future<void> startMediaAndPeer({
    required bool isVideo,
    required bool isCaller,
  }) async {
    final permitted = await ensureCallPermissions(isVideo: isVideo);
    if (!permitted) {
      throw StateError('Camera or microphone permission denied.');
    }
    await initRenderers();
    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': isVideo
          ? {
              'facingMode': 'user',
              'width': {'ideal': 1280},
              'height': {'ideal': 720},
            }
          : false,
    });
    localRenderer.srcObject = _localStream;

    final pc = await createPeerConnection(buildRtcConfiguration());
    _peerConnection = pc;

    for (final track in _localStream!.getTracks()) {
      await pc.addTrack(track, _localStream!);
    }

    pc.onIceCandidate = (candidate) {
      if (_disposed || candidate.candidate == null) return;
      onIceCandidate({
        'candidate': candidate.candidate,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      });
    };

    pc.onTrack = (event) {
      if (_disposed || event.streams.isEmpty) return;
      final stream = event.streams.first;
      remoteRenderer.srcObject = stream;
      onRemoteStream(stream.getVideoTracks().isNotEmpty);
    };

    pc.onDataChannel = (channel) {
      if (channel.label == 'subtitles') {
        _attachDataChannel(channel);
      }
    };

    if (isCaller) {
      final dcInit = RTCDataChannelInit()..ordered = true;
      final channel = await pc.createDataChannel('subtitles', dcInit);
      _attachDataChannel(channel);
    }
  }

  void _attachDataChannel(RTCDataChannel channel) {
    _subtitleChannel = channel;
    channel.onDataChannelState = (state) {
      if (_disposed) return;
      onDataChannelStateChanged(state == RTCDataChannelState.RTCDataChannelOpen);
    };
    channel.onMessage = (message) {
      if (_disposed || message.isBinary) return;
      try {
        final decoded = jsonDecode(message.text) as Map<String, dynamic>;
        onSubtitleReceived(
          CallSubtitleEntry.fromPayload(decoded, viaDataChannel: true),
        );
      } catch (_) {}
    };
    if (channel.state == RTCDataChannelState.RTCDataChannelOpen) {
      onDataChannelStateChanged(true);
    }
  }

  Future<Map<String, dynamic>> createOffer() async {
    final pc = _peerConnection!;
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    return {'sdp': offer.sdp, 'type': offer.type};
  }

  Future<Map<String, dynamic>> acceptOfferAndCreateAnswer(
    Map<String, dynamic> offerMap,
  ) async {
    final pc = _peerConnection!;
    await pc.setRemoteDescription(
      RTCSessionDescription(
        offerMap['sdp'] as String?,
        offerMap['type'] as String?,
      ),
    );
    _hasRemoteDescription = true;
    await _flushPendingCandidates();

    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);
    return {'sdp': answer.sdp, 'type': answer.type};
  }

  Future<void> setRemoteAnswer(Map<String, dynamic> answerMap) async {
    final pc = _peerConnection;
    if (pc == null) return;
    await pc.setRemoteDescription(
      RTCSessionDescription(
        answerMap['sdp'] as String?,
        answerMap['type'] as String?,
      ),
    );
    _hasRemoteDescription = true;
    await _flushPendingCandidates();
  }

  Future<void> addIceCandidate(Map<String, dynamic> candidateMap) async {
    final candidate = RTCIceCandidate(
      candidateMap['candidate'] as String?,
      candidateMap['sdpMid'] as String?,
      (candidateMap['sdpMLineIndex'] as num?)?.toInt(),
    );
    if (!_hasRemoteDescription || _peerConnection == null) {
      _pendingCandidates.add(candidate);
      return;
    }
    await _peerConnection!.addCandidate(candidate);
  }

  Future<void> _flushPendingCandidates() async {
    final pc = _peerConnection;
    if (pc == null || _pendingCandidates.isEmpty) return;
    for (final c in List<RTCIceCandidate>.from(_pendingCandidates)) {
      await pc.addCandidate(c);
    }
    _pendingCandidates.clear();
  }

  /// Sends a subtitle entry over P2P DataChannel if open; returns `false` otherwise.
  Future<bool> sendSubtitleOverDataChannel(CallSubtitleEntry entry) async {
    final ch = _subtitleChannel;
    if (ch == null || ch.state != RTCDataChannelState.RTCDataChannelOpen) {
      return false;
    }
    try {
      await ch.send(RTCDataChannelMessage(jsonEncode(entry.toPayload())));
      return true;
    } catch (_) {
      return false;
    }
  }

  void toggleMic(bool muted) {
    for (final track
        in _localStream?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      track.enabled = !muted;
    }
  }

  void toggleCamera(bool enabled) {
    for (final track
        in _localStream?.getVideoTracks() ?? const <MediaStreamTrack>[]) {
      track.enabled = enabled;
    }
  }

  Future<void> switchCamera() async {
    final tracks = _localStream?.getVideoTracks() ?? const <MediaStreamTrack>[];
    if (tracks.isEmpty) return;
    try {
      await Helper.switchCamera(tracks.first);
    } catch (_) {}
  }

  Future<void> setSpeakerphone(bool enabled) async {
    try {
      await Helper.setSpeakerphoneOn(enabled);
    } catch (_) {}
  }

  Future<void> dispose() async {
    _disposed = true;
    try {
      await _subtitleChannel?.close();
    } catch (_) {}
    try {
      for (final track in _localStream?.getTracks() ?? const <MediaStreamTrack>[]) {
        await track.stop();
      }
      await _localStream?.dispose();
    } catch (_) {}
    try {
      await _peerConnection?.close();
    } catch (_) {}
    if (_renderersInitialized) {
      localRenderer.srcObject = null;
      remoteRenderer.srcObject = null;
      await localRenderer.dispose();
      await remoteRenderer.dispose();
    }
  }
}
