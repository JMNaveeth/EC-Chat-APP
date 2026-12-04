import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/chat_message.dart';

/// Chat composer bar with quoted reply banner, typing trigger, attachment
/// button, text send, and voice note recording (`record`).
class ChatInputBar extends StatefulWidget {
  const ChatInputBar({
    super.key,
    required this.replyingTo,
    required this.peerName,
    required this.currentUserId,
    required this.onCancelReply,
    required this.onTyping,
    required this.onOpenAttachments,
    required this.onSendText,
    required this.onSendVoiceNote,
    required this.onError,
  });

  final ChatMessage? replyingTo;
  final String peerName;
  final String currentUserId;
  final VoidCallback onCancelReply;
  final VoidCallback onTyping;
  final VoidCallback onOpenAttachments;
  final Future<void> Function(String text) onSendText;
  final Future<void> Function(Uint8List bytes, String? localPath, int durationMs)
      onSendVoiceNote;
  final void Function(String message) onError;

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final TextEditingController _textController = TextEditingController();
  final AudioRecorder _recorder = AudioRecorder();

  bool _hasText = false;
  bool _isRecording = false;
  Timer? _recordTimer;
  int _elapsedSeconds = 0;

  @override
  void dispose() {
    _recordTimer?.cancel();
    _textController.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _sendText() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    _textController.clear();
    setState(() => _hasText = false);
    await widget.onSendText(text);
  }

  Future<void> _startRecording() async {
    if (kIsWeb) {
      widget.onError('Voice recording is supported on mobile/desktop builds.');
      return;
    }
    try {
      final granted = await _recorder.hasPermission();
      if (!granted) {
        widget.onError('Microphone permission denied.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final outPath = p.join(
        dir.path,
        'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
      );
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: outPath,
      );
      _elapsedSeconds = 0;
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsedSeconds++);
      });
      setState(() => _isRecording = true);
    } catch (e) {
      widget.onError('Could not start recording: $e');
    }
  }

  Future<void> _stopRecording({required bool send}) async {
    _recordTimer?.cancel();
    final durationMs = _elapsedSeconds * 1000;
    try {
      final path = await _recorder.stop();
      setState(() {
        _isRecording = false;
        _elapsedSeconds = 0;
      });
      if (!send || path == null || path.isEmpty) return;
      final file = File(path);
      if (!await file.exists()) return;
      final bytes = await file.readAsBytes();
      await widget.onSendVoiceNote(bytes, path, durationMs);
    } catch (e) {
      setState(() => _isRecording = false);
      widget.onError('Recording failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reply = widget.replyingTo;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(alpha: 0.94),
          border: Border(
            top: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (reply != null)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  border: const Border(
                    left: BorderSide(color: AppColors.cyan, width: 3),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            reply.senderId == widget.currentUserId
                                ? 'Replying to Yourself'
                                : 'Replying to ${widget.peerName}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.cyan,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            reply.previewText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: widget.onCancelReply,
                    ),
                  ],
                ),
              ),
            if (_isRecording)
              Row(
                children: [
                  const Icon(Icons.mic_rounded, color: AppColors.rose),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Recording… ${(_elapsedSeconds ~/ 60)}:${(_elapsedSeconds % 60).toString().padLeft(2, '0')}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _stopRecording(send: false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _stopRecording(send: true),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: const Text('Send'),
                  ),
                ],
              )
            else
              Row(
                children: [
                  IconButton(
                    tooltip: 'Attach media, location, or contact',
                    onPressed: widget.onOpenAttachments,
                    icon: const Icon(Icons.add_circle_outline_rounded),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (value) {
                        final nonEmpty = value.trim().isNotEmpty;
                        if (nonEmpty != _hasText) {
                          setState(() => _hasText = nonEmpty);
                        }
                        if (nonEmpty) widget.onTyping();
                      },
                      decoration: const InputDecoration(
                        hintText: 'Message...',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_hasText)
                    FilledButton(
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: const EdgeInsets.all(12),
                        minimumSize: const Size(44, 44),
                      ),
                      onPressed: _sendText,
                      child: const Icon(Icons.send_rounded, size: 20),
                    )
                  else
                    IconButton.filledTonal(
                      tooltip: 'Record voice note',
                      onPressed: _startRecording,
                      icon: const Icon(Icons.mic_rounded),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
