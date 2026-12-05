import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Frosted-glass (`BackdropFilter`) bottom dock with 7 call & AI controls.
class CallControlDock extends StatelessWidget {
  const CallControlDock({
    super.key,
    required this.isVideoCall,
    required this.isMicMuted,
    required this.isCameraEnabled,
    required this.isSpeakerOn,
    required this.isAiTranslateOn,
    required this.isDubbingOn,
    required this.onToggleMic,
    required this.onToggleSpeaker,
    required this.onToggleCamera,
    required this.onSwitchCamera,
    required this.onToggleAiTranslate,
    required this.onToggleDubbing,
    required this.onEndCall,
  });

  final bool isVideoCall;
  final bool isMicMuted;
  final bool isCameraEnabled;
  final bool isSpeakerOn;
  final bool isAiTranslateOn;
  final bool isDubbingOn;
  final VoidCallback onToggleMic;
  final VoidCallback onToggleSpeaker;
  final VoidCallback onToggleCamera;
  final VoidCallback onSwitchCamera;
  final VoidCallback onToggleAiTranslate;
  final VoidCallback onToggleDubbing;
  final VoidCallback onEndCall;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.darkGlassSurface,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: AppColors.darkBorder),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceEvenly,
                runSpacing: 10,
                spacing: 6,
                children: [
                  _DockButton(
                    icon: isMicMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                    label: isMicMuted ? 'Muted' : 'Mic',
                    active: !isMicMuted,
                    onTap: onToggleMic,
                  ),
                  _DockButton(
                    icon: isSpeakerOn
                        ? Icons.volume_up_rounded
                        : Icons.hearing_rounded,
                    label: 'Speaker',
                    active: isSpeakerOn,
                    onTap: onToggleSpeaker,
                  ),
                  if (isVideoCall) ...[
                    _DockButton(
                      icon: isCameraEnabled
                          ? Icons.videocam_rounded
                          : Icons.videocam_off_rounded,
                      label: 'Camera',
                      active: isCameraEnabled,
                      onTap: onToggleCamera,
                    ),
                    _DockButton(
                      icon: Icons.cameraswitch_rounded,
                      label: 'Flip',
                      active: true,
                      onTap: onSwitchCamera,
                    ),
                  ],
                  _DockButton(
                    icon: Icons.translate_rounded,
                    label: 'AI Sub',
                    active: isAiTranslateOn,
                    accentColor: AppColors.cyan,
                    onTap: onToggleAiTranslate,
                  ),
                  _DockButton(
                    icon: Icons.record_voice_over_rounded,
                    label: 'Dubbing',
                    active: isDubbingOn,
                    accentColor: AppColors.emerald,
                    onTap: onToggleDubbing,
                  ),
                  _DockButton(
                    icon: Icons.call_end_rounded,
                    label: 'End',
                    active: true,
                    backgroundColor: AppColors.rose,
                    onTap: onEndCall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockButton extends StatelessWidget {
  const _DockButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.accentColor,
    this.backgroundColor,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final Color? accentColor;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ??
        (active
            ? (accentColor ?? AppColors.indigo).withValues(alpha: 0.24)
            : AppColors.darkCard.withValues(alpha: 0.7));
    final fg = backgroundColor != null
        ? Colors.white
        : (active ? (accentColor ?? Colors.white) : AppColors.darkTextMuted);

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: SizedBox(
        width: 56,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              child: Icon(icon, color: fg, size: 21),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                color: AppColors.darkTextSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
