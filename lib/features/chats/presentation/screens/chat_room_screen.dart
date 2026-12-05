import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/env_config.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/uuid_v4.dart';
import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../../calls/domain/models/call_models.dart';
import '../../domain/models/chat_conversation.dart';
import '../../domain/models/chat_message.dart';
import '../providers/chat_list_notifier.dart';
import '../providers/chat_room_notifier.dart';
import '../widgets/chat_input_bar.dart';
import '../widgets/chat_room_helpers.dart';
import '../widgets/chat_wallpaper_painter.dart';
import '../widgets/message_actions_sheet.dart';
import '../widgets/message_bubble.dart';
import '../widgets/smart_reply_bar.dart';

/// WhatsApp-grade 1:1 chat room with geometric wallpaper, sticky date chip,
/// live typing/online subtitle, swipe-to-reply, reactions, and cloud media.
class ChatRoomScreen extends ConsumerStatefulWidget {
  const ChatRoomScreen({
    super.key,
    required this.peerId,
    this.initialConversation,
  });

  final String peerId;
  final ChatConversation? initialConversation;

  @override
  ConsumerState<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends ConsumerState<ChatRoomScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _showSnack(String text, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: isError ? AppColors.rose : null,
        ),
      );
  }

  Future<void> _onMessageLongPress(
    ChatMessage message,
    bool isMine,
    ChatRoomNotifier notifier,
  ) async {
    final result = await showMessageActionsSheet(
      context,
      message: message,
      isMine: isMine,
      showSmartAi: EnvConfig.hasGeminiKey &&
          message.translatableSourceText.trim().isNotEmpty,
      showSmartAi: EnvConfig.hasGeminiKey &&
          message.translatableSourceText.trim().isNotEmpty,
    );
    if (result == null || !mounted) return;

    if (result.emoji != null) {
      await notifier.toggleReaction(message, result.emoji!);
      return;
    }

    switch (result.action) {
      case MessageActionType.reply:
        notifier.setReplyingTo(message);
      case MessageActionType.copy:
        await Clipboard.setData(ClipboardData(text: message.content));
        _showSnack('Message copied');
      case MessageActionType.forward:
        final convos = ref.read(chatListNotifierProvider).conversations;
        final target = await showForwardPickerDialog(
          context,
          conversations: convos,
        );
        if (target != null) {
          await notifier.forwardMessage(message, target.peerId);
          _showSnack('Forwarded to ${target.peerName}');
        }
      case MessageActionType.smartAiRetranslate:
        final ok = await notifier.smartAiRetranslate(message);
        _showSnack(
          ok ? 'Re-translated with Gemini AI' : 'Smart AI translation unavailable',
          isError: !ok,
        );
      case MessageActionType.smartAiRetranslate:
        final ok = await notifier.smartAiRetranslate(message);
        _showSnack(
          ok ? 'Re-translated with Gemini AI' : 'Smart AI translation unavailable',
          isError: !ok,
        );
      case MessageActionType.deleteForMe:
        await notifier.deleteForMe(message);
      case MessageActionType.deleteForEveryone:
        try {
          await notifier.deleteForEveryone(message);
        } catch (e) {
          _showSnack(e.toString(), isError: true);
        }
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final roomState = ref.watch(chatRoomNotifierProvider(widget.peerId));
    final notifier = ref.read(chatRoomNotifierProvider(widget.peerId).notifier);
    final currentProfile =
        ref.watch(authNotifierProvider.select((s) => s.profile));
    final currentUserId = currentProfile?.id ?? '';
    final preferredLang = currentProfile?.preferredLanguage ?? 'en';
    final currentProfile =
        ref.watch(authNotifierProvider.select((s) => s.profile));
    final currentUserId = currentProfile?.id ?? '';
    final preferredLang = currentProfile?.preferredLanguage ?? 'en';
    final listConvos = ref.watch(
      chatListNotifierProvider.select((s) => s.conversations),
    );
    final convo = listConvos.cast<ChatConversation?>().firstWhere(
          (c) => c?.peerId == widget.peerId,
          orElse: () => widget.initialConversation,
        );
    final peerName = convo?.peerName ?? 'Chat';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final messages = roomState.messages;
    final stickyDate = messages.isNotEmpty
        ? ChatDateChip.formatDayLabel(messages.first.createdAt)
        : null;
    final lastIncoming = messages.isNotEmpty &&
            messages.last.senderId != currentUserId &&
            messages.last.translatableSourceText.trim().isNotEmpty
        ? (messages.last.translatedText ??
            messages.last.translatableSourceText)
        : null;

    return Scaffold(
      appBar: ChatRoomAppBar(
        peerName: peerName,
        conversation: convo,
        isPeerTyping: roomState.isPeerTyping,
        onVoiceCall: () => context.push(
          AppRoutes.call,
          extra: CallScreenArgs(
            callId: generateUuidV4(),
            peerId: widget.peerId,
            peerName: peerName,
            peerAvatarUrl: convo?.peerAvatarUrl,
            peerLanguage: convo?.peerLanguage ?? 'en',
            callType: CallType.audio,
            isOutgoing: true,
          ),
        ),
        onVideoCall: () => context.push(
          AppRoutes.call,
          extra: CallScreenArgs(
            callId: generateUuidV4(),
            peerId: widget.peerId,
            peerName: peerName,
            peerAvatarUrl: convo?.peerAvatarUrl,
            peerLanguage: convo?.peerLanguage ?? 'en',
            callType: CallType.video,
            isOutgoing: true,
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: ChatWallpaperPainter(isDark: isDark),
                  ),
                ),
                if (roomState.isLoading && messages.isEmpty)
                  const Center(child: CircularProgressIndicator())
                else
                  ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(0, 44, 0, 16),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final msg = messages[index];
                      final currentDay =
                          ChatDateChip.formatDayLabel(msg.createdAt);
                      final prevDay = index > 0
                          ? ChatDateChip.formatDayLabel(
                              messages[index - 1].createdAt,
                            )
                          : null;
                      final showDateChip = index > 0 && currentDay != prevDay;
                      final isMine = msg.senderId == currentUserId;

                      return Column(
                        children: [
                          if (showDateChip) ChatDateChip(label: currentDay),
                          MessageBubble(
                            message: msg,
                            isMine: isMine,
                            onReply: () => notifier.setReplyingTo(msg),
                            onLongPress: () =>
                                _onMessageLongPress(msg, isMine, notifier),
                            onReactionTap: (emoji) =>
                                notifier.toggleReaction(msg, emoji),
                          ),
                        ],
                      );
                    },
                  ),
                if (stickyDate != null)
                  Positioned(
                    top: 8,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: Center(child: ChatDateChip(label: stickyDate)),
                    ),
                  ),
              ],
            ),
          ),
          SmartReplyBar(
            lastIncomingText: lastIncoming,
            userLanguage: preferredLang,
            peerLanguage: convo?.peerLanguage,
            onSelectReply: (reply) => notifier.sendMessage(
              content: reply,
              type: MessageType.text,
              peerName: peerName,
            ),
          ),
          ChatInputBar(
            replyingTo: roomState.replyingTo,
            peerName: peerName,
            currentUserId: currentUserId,
            preferredLanguage: preferredLang,
            preferredLanguage: preferredLang,
            onCancelReply: () => notifier.setReplyingTo(null),
            onTyping: notifier.onInputChanged,
            onOpenAttachments: () => openChatRoomAttachments(
              context: context,
              notifier: notifier,
              peerName: peerName,
              onError: (msg) => _showSnack(msg, isError: true),
            ),
            onSendText: (text) => notifier.sendMessage(
              content: text,
              type: MessageType.text,
              peerName: peerName,
            ),
            onSendVoiceNote: (bytes, path, durationMs, transcript) =>
                notifier.sendMessage(
              content: transcript,
            onSendVoiceNote: (bytes, path, durationMs, transcript) =>
                notifier.sendMessage(
              content: transcript,
              type: MessageType.audio,
              peerName: peerName,
              mediaBytes: bytes,
              localPath: path,
              extraMetadata: {
                'duration_ms': durationMs,
                if (transcript.isNotEmpty) 'transcript': transcript,
                'source_lang': preferredLang,
              },
              extraMetadata: {
                'duration_ms': durationMs,
                if (transcript.isNotEmpty) 'transcript': transcript,
                'source_lang': preferredLang,
              },
            ),
            onError: (msg) => _showSnack(msg, isError: true),
          ),
        ],
      ),
    );
  }
}
