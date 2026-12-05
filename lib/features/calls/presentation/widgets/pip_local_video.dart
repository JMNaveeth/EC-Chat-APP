import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../../../core/theme/app_colors.dart';

/// Draggable Picture-in-Picture (PiP) local camera preview overlay.
class PipLocalVideo extends StatefulWidget {
  const PipLocalVideo({
    super.key,
    required this.renderer,
    required this.isCameraEnabled,
  });

  final RTCVideoRenderer renderer;
  final bool isCameraEnabled;

  @override
  State<PipLocalVideo> createState() => _PipLocalVideoState();
}

class _PipLocalVideoState extends State<PipLocalVideo> {
  double _right = 16;
  double _top = 92;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    const pipWidth = 112.0;
    const pipHeight = 156.0;

    return Positioned(
      right: _right,
      top: _top,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            _right = (_right - details.delta.dx)
                .clamp(12.0, size.width - pipWidth - 12);
            _top = (_top + details.delta.dy)
                .clamp(70.0, size.height - pipHeight - 170);
          });
        },
        child: Container(
          width: pipWidth,
          height: pipHeight,
          decoration: BoxDecoration(
            color: AppColors.darkCard,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.cyan.withValues(alpha: 0.65)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: widget.isCameraEnabled
              ? RTCVideoView(
                  widget.renderer,
                  mirror: true,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                )
              : const Center(
                  child: Icon(
                    Icons.videocam_off_rounded,
                    color: AppColors.darkTextSecondary,
                    size: 30,
                  ),
                ),
        ),
      ),
    );
  }
}
