import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Cross-platform voice note player (Android, iOS, Windows, macOS, Linux, Web)
/// with stylized waveform bars and `1x / 1.5x / 2x` playback speed toggle.
class VoiceNotePlayer extends StatefulWidget {
  const VoiceNotePlayer({
    super.key,
    this.mediaUrl,
    this.localPath,
    this.durationMs,
    required this.isMine,
  });

  final String? mediaUrl;
  final String? localPath;
  final int? durationMs;
  final bool isMine;

  @override
  State<VoiceNotePlayer> createState() => _VoiceNotePlayerState();
}

class _VoiceNotePlayerState extends State<VoiceNotePlayer> {
  static const List<double> _bars = [
    0.35, 0.7, 0.5, 0.9, 0.6, 0.4, 0.85, 0.65,
    0.45, 0.95, 0.55, 0.75, 0.4, 0.8, 0.5, 0.6,
  ];
  static const List<double> _speeds = [1.0, 1.5, 2.0];

  late final AudioPlayer _player;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  bool _isPlaying = false;
  bool _hasStarted = false;
  int _speedIndex = 0;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();
    if (widget.durationMs != null && widget.durationMs! > 0) {
      _duration = Duration(milliseconds: widget.durationMs!);
    }

    _stateSub = _player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      if (state == PlayerState.completed) {
        setState(() {
          _isPlaying = false;
          _hasStarted = false;
          _position = Duration.zero;
        });
      } else {
        setState(() => _isPlaying = state == PlayerState.playing);
      }
    });
    _posSub = _player.onPositionChanged.listen((pos) {
      if (mounted) setState(() => _position = pos);
    });
    _durSub = _player.onDurationChanged.listen((dur) {
      if (mounted && dur > Duration.zero) {
        setState(() => _duration = dur);
      }
    });
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Source? _resolveSource() {
    final local = widget.localPath;
    if (!kIsWeb && local != null && local.isNotEmpty) {
      if (File(local).existsSync()) {
        return DeviceFileSource(local);
      }
    }
    final url = widget.mediaUrl;
    if (url != null && url.isNotEmpty) {
      return UrlSource(url);
    }
    return null;
  }

  Future<void> _togglePlay() async {
    try {
      if (_isPlaying) {
        await _player.pause();
        return;
      }
      if (_hasStarted) {
        await _player.resume();
        return;
      }
      final source = _resolveSource();
      if (source == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No playable audio source available.')),
          );
        }
        return;
      }
      await _player.play(source);
      await _player.setPlaybackRate(_speeds[_speedIndex]);
      _hasStarted = true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to play voice note.')),
        );
      }
    }
  }

  Future<void> _cycleSpeed() async {
    final nextIndex = (_speedIndex + 1) % _speeds.length;
    setState(() => _speedIndex = nextIndex);
    try {
      await _player.setPlaybackRate(_speeds[nextIndex]);
    } catch (_) {}
  }

  String _formatDuration(Duration d) {
    final totalSecs = d.inSeconds;
    final mins = (totalSecs ~/ 60).toString().padLeft(1, '0');
    final secs = (totalSecs % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = _duration.inMilliseconds;
    final progress = totalMs > 0
        ? (_position.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final activeColor = widget.isMine ? AppColors.cyan : AppColors.indigo;
    final inactiveColor = Theme.of(context)
        .colorScheme
        .onSurfaceVariant
        .withValues(alpha: 0.35);
    final speed = _speeds[_speedIndex];
    final speedLabel = speed == 1.0
        ? '1x'
        : speed == 1.5
            ? '1.5x'
            : '2x';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: _togglePlay,
          icon: Icon(
            _isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
            size: 34,
            color: activeColor,
          ),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        ),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(_bars.length, (index) {
                final filled = (index / _bars.length) <= progress;
                return Container(
                  width: 3,
                  height: 22 * _bars[index],
                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                  decoration: BoxDecoration(
                    color: filled ? activeColor : inactiveColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                );
              }),
            ),
            const SizedBox(height: 4),
            Text(
              _isPlaying
                  ? _formatDuration(_position)
                  : _formatDuration(_duration),
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
        const SizedBox(width: 8),
        InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: _cycleSpeed,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: activeColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              speedLabel,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: activeColor,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
