import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/chat_message.dart';
import 'tanglish_convert_button.dart';
import 'voice_recorder_helper.dart';

/// Chat composer bar with quoted reply banner, typing trigger, attachment
/// button, Tanglish → தமிழ் button, text send, and voice note recording.
class ChatInputBar extends StatefulWidget {
  const ChatInputBar({
    super.key,
    required this.replyingTo,
    required this.peerName,
    required this.currentUserId,
    required this.preferredLanguage,
    required this.preferredLanguage,
    required this.onCancelReply,
    required this.onTyping,
    this.onOpenAttachments,
    required this.onSendText,
    required this.onSendVoiceNote,
    required this.onError,
  });

  final ChatMessage? replyingTo;
  final String peerName;
  final String currentUserId;
  final String preferredLanguage;
  final String preferredLanguage;
  final VoidCallback onCancelReply;
  final VoidCallback onTyping;
  final VoidCallback? onOpenAttachments;
  final Future<void> Function(String text) onSendText;
  final Future<void> Function(
    Uint8List bytes,
    String? localPath,
    int durationMs,
    String transcript,
  ) onSendVoiceNote;
  final Future<void> Function(
    Uint8List bytes,
    String? localPath,
    int durationMs,
    String transcript,
  ) onSendVoiceNote;
  final void Function(String message) onError;

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final TextEditingController _textController = TextEditingController();
  final VoiceRecorderHelper _voiceHelper = VoiceRecorderHelper();
  final VoiceRecorderHelper _voiceHelper = VoiceRecorderHelper();

  bool _hasText = false;
  bool _isRecording = false;
  Timer? _recordTimer;
  int _elapsedSeconds = 0;
  String _liveTranscript = '';
  String _liveTranscript = '';

  @override
  void dispose() {
    _recordTimer?.cancel();
    _textController.dispose();
    _voiceHelper.dispose();
    _voiceHelper.dispose();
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
    try {
      await _voiceHelper.start(
        preferredLanguage: widget.preferredLanguage,
        onTranscriptChanged: (partial) {
          if (mounted) setState(() => _liveTranscript = partial);
        },
    try {
      await _voiceHelper.start(
        preferredLanguage: widget.preferredLanguage,
        onTranscriptChanged: (partial) {
          if (mounted) setState(() => _liveTranscript = partial);
        },
      );
      _elapsedSeconds = 0;
      _liveTranscript = '';
      _liveTranscript = '';
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsedSeconds++);
      });
      setState(() => _isRecording = true);
    } catch (e) {
      widget.onError(e.toString());
      widget.onError(e.toString());
    }
  }

  Future<void> _stopRecording({required bool send}) async {
    _recordTimer?.cancel();
    final durationMs = _elapsedSeconds * 1000;
    try {
      final recorded = await _voiceHelper.stop(send: send);
      final recorded = await _voiceHelper.stop(send: send);
      setState(() {
        _isRecording = false;
        _elapsedSeconds = 0;
        _liveTranscript = '';
        _liveTranscript = '';
      });
      if (recorded == null) return;
      await widget.onSendVoiceNote(
        recorded.bytes,
        recorded.localPath,
        durationMs,
        recorded.transcript,
      );
      if (recorded == null) return;
      await widget.onSendVoiceNote(
        recorded.bytes,
        recorded.localPath,
        durationMs,
        recorded.transcript,
      );
    } catch (e) {
      setState(() {
        _isRecording = false;
        _liveTranscript = '';
      });
      setState(() {
        _isRecording = false;
        _liveTranscript = '';
      });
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
            if (_isRecording && _liveTranscript.isNotEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.indigo.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _liveTranscript,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            if (_isRecording && _liveTranscript.isNotEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.indigo.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _liveTranscript,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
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
                  if (widget.onOpenAttachments != null)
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
                  const SizedBox(width: 6),
                  TanglishConvertButton(
                    controller: _textController,
                    onTextUpdated: () {
                      setState(
                        () => _hasText = _textController.text.trim().isNotEmpty,
                      );
                    },
                    onFeedback: widget.onError,
                  ),
                  const SizedBox(width: 6),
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
