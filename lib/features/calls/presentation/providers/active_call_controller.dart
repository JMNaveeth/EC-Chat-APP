import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../../translation/data/free_translation_engine.dart';
import '../../data/call_live_translator.dart';
import '../../data/call_signaling_service.dart';
import '../../data/push_notification_service.dart';
import '../../data/webrtc_call_service.dart';
import '../../domain/models/call_models.dart';
import 'active_call_state.dart';
import 'call_history_notifier.dart';
import 'call_session_helpers.dart';
import 'incoming_call_guard_provider.dart';

/// Orchestrates WebRTC peer setup, Supabase signaling, P2P DataChannel subtitles,
/// live STT->Translate->TTS dubbing, and call history persistence.
class ActiveCallController extends Notifier<ActiveCallState> {
  ActiveCallController(this.args);

  final CallScreenArgs args;

  late final WebRtcCallService webrtc;
  late final CallLiveTranslator _translator;
  StreamSubscription<CallSignalEvent>? _signalSub;
  Timer? _durationTimer;
  Timer? _subtitleFadeTimer;
  DateTime _startedAt = DateTime.now().toUtc();
  DateTime? _answeredAt;
  bool _ended = false;

  CallSignalingService get _signaling => ref.read(callSignalingServiceProvider);

  @override
  ActiveCallState build() {
    final auth = ref.read(authNotifierProvider);
    final engine = ref.read(freeTranslationEngineProvider);
    final signaling = ref.read(callSignalingServiceProvider);
    final guard = ref.read(incomingCallGuardProvider.notifier);

    _translator = CallLiveTranslator(engine: engine);
    webrtc = WebRtcCallService(
      onIceCandidate: (candidate) {
        if (auth.isPreviewMode) return;
        unawaited(
          signaling.sendSignal(
            targetUserId: args.peerId,
            type: CallSignalType.webrtcIceCandidate,
            payload: {'call_id': args.callId, 'candidate': candidate},
          ),
        );
      },
      onRemoteStream: (hasVideo) {
        state = state.copyWith(hasRemoteVideo: hasVideo);
        _markCallOngoing();
      },
      onDataChannelStateChanged: (isOpen) {
        state = state.copyWith(isDataChannelOpen: isOpen);
      },
      onSubtitleReceived: _handleIncomingSubtitle,
    );

    ref.onDispose(() {
      _durationTimer?.cancel();
      _subtitleFadeTimer?.cancel();
      _signalSub?.cancel();
      unawaited(_translator.dispose());
      unawaited(webrtc.dispose());
      Future.microtask(() => guard.setActiveCallId(null));
    });

    Future.microtask(_startSession);
    return ActiveCallState(
      isCameraEnabled: args.callType == CallType.video,
      isSpeakerOn: args.callType == CallType.video,
      statusLabel: args.isOutgoing ? 'Ringing…' : 'Connecting…',
    );
  }

  Future<void> _startSession() async {
    _startedAt = DateTime.now().toUtc();
    final auth = ref.read(authNotifierProvider);
    final profile = auth.profile;
    if (profile == null) return;

    ref.read(incomingCallGuardProvider.notifier).setActiveCallId(args.callId);

    if (auth.isPreviewMode) {
      state = state.copyWith(
        status: CallStatus.ongoing,
        statusLabel: 'Preview Connected',
      );
      _startCallTimer();
      return;
    }

    _signalSub = _signaling.events.listen(_handleSignalEvent);
    try {
      await webrtc.startMediaAndPeer(
        isVideo: args.callType == CallType.video,
        isCaller: args.isOutgoing,
      );
      await webrtc.setSpeakerphone(state.isSpeakerOn);
    } catch (_) {
      state = state.copyWith(statusLabel: 'Media unavailable');
    }

    if (args.isOutgoing) {
      await CallSessionHelpers.dispatchOutgoingInvite(
        signaling: _signaling,
        pushService: ref.read(pushNotificationServiceProvider),
        args: args,
        callerId: profile.id,
        callerName: profile.name.isEmpty ? profile.profileId : profile.name,
        callerAvatarUrl: profile.profileImageUrl,
        callerLanguage: profile.preferredLanguage,
        startedAt: _startedAt,
      );
    } else {
      await _signaling.sendSignal(
        targetUserId: args.peerId,
        type: CallSignalType.callAccepted,
        payload: {'call_id': args.callId, 'acceptor_id': profile.id},
      );
    }

    if (state.isAiTranslateOn) {
      await _startLiveTranslator();
    }
  }

  void _handleSignalEvent(CallSignalEvent event) {
    if (_ended) return;
    CallSessionHelpers.handleSignalEvent(
      event: event,
      args: args,
      webrtc: webrtc,
      signaling: _signaling,
      onOngoing: _markCallOngoing,
      onSubtitle: _handleIncomingSubtitle,
      onRemoteEnded: () => endCall(notifyPeer: false, remoteEnded: true),
    );
  }

  void _markCallOngoing() {
    if (state.status == CallStatus.ongoing) return;
    _answeredAt ??= DateTime.now().toUtc();
    state = state.copyWith(status: CallStatus.ongoing, statusLabel: 'Connected');
    _startCallTimer();
  }

  void _startCallTimer() {
    _durationTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      state = state.copyWith(elapsedSeconds: state.elapsedSeconds + 1);
    });
  }

  Future<void> _startLiveTranslator() async {
    final profile = ref.read(authNotifierProvider).profile;
    if (profile == null) return;
    await _translator.startListening(
      myLanguage: profile.preferredLanguage,
      peerLanguage: args.peerLanguage,
      myUserId: profile.id,
      onTranslated: (entry) async {
        final sentViaDc = await webrtc.sendSubtitleOverDataChannel(entry);
        if (!sentViaDc) {
          await _signaling.sendSignal(
            targetUserId: args.peerId,
            type: CallSignalType.receiveSubtitle,
            payload: {'call_id': args.callId, ...entry.toPayload()},
          );
        }
        _appendSubtitle(entry.copyWith(viaDataChannel: sentViaDc));
      },
    );
  }

  void _handleIncomingSubtitle(CallSubtitleEntry entry) {
    _appendSubtitle(entry);
    if (state.isDubbingOn) {
      final myLang =
          ref.read(authNotifierProvider).profile?.preferredLanguage ?? 'en';
      unawaited(
        _translator.speakDubbed(text: entry.translatedText, myLanguage: myLang),
      );
    }
  }

  void _appendSubtitle(CallSubtitleEntry entry) {
    final nextHistory = [...state.transcriptHistory, entry];
    state = state.copyWith(
      activeSubtitle: entry,
      transcriptHistory: nextHistory,
    );
    _subtitleFadeTimer?.cancel();
    _subtitleFadeTimer = Timer(const Duration(seconds: 5), () {
      state = state.copyWith(clearActiveSubtitle: true);
    });
  }

  void toggleMic() {
    final next = !state.isMicMuted;
    webrtc.toggleMic(next);
    state = state.copyWith(isMicMuted: next);
  }

  void toggleCamera() {
    final next = !state.isCameraEnabled;
    webrtc.toggleCamera(next);
    state = state.copyWith(isCameraEnabled: next);
  }

  Future<void> switchCamera() => webrtc.switchCamera();

  Future<void> toggleSpeaker() async {
    final next = !state.isSpeakerOn;
    await webrtc.setSpeakerphone(next);
    state = state.copyWith(isSpeakerOn: next);
  }

  Future<void> toggleAiTranslate() async {
    final next = !state.isAiTranslateOn;
    state = state.copyWith(isAiTranslateOn: next);
    if (next) {
      await _startLiveTranslator();
    } else {
      await _translator.stopListening();
    }
  }

  void toggleDubbing() {
    state = state.copyWith(isDubbingOn: !state.isDubbingOn);
  }

  Future<void> endCall({
    bool notifyPeer = true,
    bool remoteEnded = false,
  }) async {
    if (_ended) return;
    _ended = true;
    _durationTimer?.cancel();

    final auth = ref.read(authNotifierProvider);
    final userId = auth.profile?.id ?? '';

    if (notifyPeer && !auth.isPreviewMode) {
      await _signaling.sendSignal(
        targetUserId: args.peerId,
        type: CallSignalType.callEnded,
        payload: {'call_id': args.callId},
      );
      unawaited(ref.read(pushNotificationServiceProvider).endCallKit(args.callId));
    }

    final finalStatus = CallSessionHelpers.resolveFinalStatus(
      answeredAt: _answeredAt,
      isOutgoing: args.isOutgoing,
      remoteEnded: remoteEnded,
    );

    if (userId.isNotEmpty) {
      final record = CallSessionHelpers.buildHistoryRecord(
        args: args,
        userId: userId,
        status: finalStatus,
        startedAt: _startedAt,
        answeredAt: _answeredAt,
        durationSeconds: state.elapsedSeconds,
      );
      await ref.read(callHistoryNotifierProvider.notifier).recordCall(record);
    }
    state = state.copyWith(status: finalStatus, statusLabel: 'Call ended');
  }
}

final activeCallControllerProvider = NotifierProvider.autoDispose
    .family<ActiveCallController, ActiveCallState, CallScreenArgs>(
  ActiveCallController.new,
);
