import '../../domain/models/call_models.dart';

/// Immutable UI state for [CallScreen].
class ActiveCallState {
  const ActiveCallState({
    this.status = CallStatus.ringing,
    this.isMicMuted = false,
    this.isCameraEnabled = true,
    this.isSpeakerOn = true,
    this.isAiTranslateOn = true,
    this.isDubbingOn = false,
    this.isDataChannelOpen = false,
    this.hasRemoteVideo = false,
    this.elapsedSeconds = 0,
    this.activeSubtitle,
    this.transcriptHistory = const [],
    this.statusLabel = 'Calling…',
  });

  final CallStatus status;
  final bool isMicMuted;
  final bool isCameraEnabled;
  final bool isSpeakerOn;
  final bool isAiTranslateOn;
  final bool isDubbingOn;
  final bool isDataChannelOpen;
  final bool hasRemoteVideo;
  final int elapsedSeconds;
  final CallSubtitleEntry? activeSubtitle;
  final List<CallSubtitleEntry> transcriptHistory;
  final String statusLabel;

  String get formattedDuration {
    final mins = (elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  ActiveCallState copyWith({
    CallStatus? status,
    bool? isMicMuted,
    bool? isCameraEnabled,
    bool? isSpeakerOn,
    bool? isAiTranslateOn,
    bool? isDubbingOn,
    bool? isDataChannelOpen,
    bool? hasRemoteVideo,
    int? elapsedSeconds,
    CallSubtitleEntry? activeSubtitle,
    bool clearActiveSubtitle = false,
    List<CallSubtitleEntry>? transcriptHistory,
    String? statusLabel,
  }) {
    return ActiveCallState(
      status: status ?? this.status,
      isMicMuted: isMicMuted ?? this.isMicMuted,
      isCameraEnabled: isCameraEnabled ?? this.isCameraEnabled,
      isSpeakerOn: isSpeakerOn ?? this.isSpeakerOn,
      isAiTranslateOn: isAiTranslateOn ?? this.isAiTranslateOn,
      isDubbingOn: isDubbingOn ?? this.isDubbingOn,
      isDataChannelOpen: isDataChannelOpen ?? this.isDataChannelOpen,
      hasRemoteVideo: hasRemoteVideo ?? this.hasRemoteVideo,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      activeSubtitle:
          clearActiveSubtitle ? null : (activeSubtitle ?? this.activeSubtitle),
      transcriptHistory: transcriptHistory ?? this.transcriptHistory,
      statusLabel: statusLabel ?? this.statusLabel,
    );
  }
}
