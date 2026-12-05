import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/call_models.dart';
import '../providers/active_call_controller.dart';
import '../widgets/call_control_dock.dart';
import '../widgets/live_subtitle_overlay.dart';
import '../widgets/pip_local_video.dart';

/// Pro WebRTC Call Screen with remote video / pulsing voice backdrop,
/// draggable PiP local camera, live DataChannel subtitles, and frosted dock.
class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({
    super.key,
    required this.args,
  });

  final CallScreenArgs args;

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  bool _popped = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _endAndPop() async {
    await ref.read(activeCallControllerProvider(widget.args).notifier).endCall();
    if (mounted && !_popped) {
      _popped = true;
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = activeCallControllerProvider(widget.args);
    final callState = ref.watch(provider);
    final controller = ref.read(provider.notifier);

    ref.listen(provider.select((s) => s.status), (_, next) {
      if ((next == CallStatus.completed ||
              next == CallStatus.missed ||
              next == CallStatus.rejected ||
              next == CallStatus.cancelled) &&
          mounted &&
          !_popped) {
        _popped = true;
        context.pop();
      }
    });

    final isVideo = widget.args.callType == CallType.video;

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (isVideo && callState.hasRemoteVideo)
            RTCVideoView(
              controller.webrtc.remoteRenderer,
              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
            )
          else
            _PulsingAvatarBackdrop(
              pulse: _pulseController,
              name: widget.args.peerName,
              avatarUrl: widget.args.peerAvatarUrl,
              statusLabel: callState.status == CallStatus.ongoing
                  ? callState.formattedDuration
                  : callState.statusLabel,
            ),
          if (isVideo)
            PipLocalVideo(
              renderer: controller.webrtc.localRenderer,
              isCameraEnabled: callState.isCameraEnabled,
            ),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.darkGlassSurface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.darkBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            callState.isDataChannelOpen
                                ? Icons.bolt_rounded
                                : Icons.wifi_tethering_rounded,
                            size: 14,
                            color: callState.isDataChannelOpen
                                ? AppColors.emerald
                                : AppColors.cyan,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${widget.args.peerName} • '
                            '${callState.status == CallStatus.ongoing ? callState.formattedDuration : callState.statusLabel}',
                            style: const TextStyle(
                              color: AppColors.darkTextPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    IconButton.filledTonal(
                      tooltip: 'Transcript history',
                      onPressed: () => showTranscriptHistorySheet(
                        context,
                        callState.transcriptHistory,
                      ),
                      icon: Badge(
                        isLabelVisible: callState.transcriptHistory.isNotEmpty,
                        label: Text('${callState.transcriptHistory.length}'),
                        child: const Icon(Icons.subtitles_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LiveSubtitleOverlay(subtitle: callState.activeSubtitle),
                const SizedBox(height: 12),
                CallControlDock(
                  isVideoCall: isVideo,
                  isMicMuted: callState.isMicMuted,
                  isCameraEnabled: callState.isCameraEnabled,
                  isSpeakerOn: callState.isSpeakerOn,
                  isAiTranslateOn: callState.isAiTranslateOn,
                  isDubbingOn: callState.isDubbingOn,
                  onToggleMic: controller.toggleMic,
                  onToggleSpeaker: controller.toggleSpeaker,
                  onToggleCamera: controller.toggleCamera,
                  onSwitchCamera: controller.switchCamera,
                  onToggleAiTranslate: controller.toggleAiTranslate,
                  onToggleDubbing: controller.toggleDubbing,
                  onEndCall: _endAndPop,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PulsingAvatarBackdrop extends StatelessWidget {
  const _PulsingAvatarBackdrop({
    required this.pulse,
    required this.name,
    required this.avatarUrl,
    required this.statusLabel,
  });

  final Animation<double> pulse;
  final String name;
  final String? avatarUrl;
  final String statusLabel;

  @override
  Widget build(BuildContext context) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'E';
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.darkBackground, AppColors.darkSurface],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: pulse,
              builder: (_, child) {
                final scale = 1.0 + pulse.value * 0.08;
                return Transform.scale(scale: scale, child: child);
              },
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.cyan.withValues(alpha: 0.45),
                    width: 2,
                  ),
                ),
                child: CircleAvatar(
                  radius: 54,
                  backgroundColor: AppColors.indigo.withValues(alpha: 0.25),
                  backgroundImage: avatarUrl != null && avatarUrl!.isNotEmpty
                      ? CachedNetworkImageProvider(avatarUrl!)
                      : null,
                  child: avatarUrl == null || avatarUrl!.isEmpty
                      ? Text(
                          initial,
                          style: const TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w700,
                            color: AppColors.cyan,
                          ),
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              name,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.darkTextPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              statusLabel,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.cyan,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
