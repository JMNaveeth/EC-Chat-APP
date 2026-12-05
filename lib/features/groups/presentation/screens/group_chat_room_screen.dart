import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/env_config.dart';
import '../../../../core/constants/app_languages.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../../chats/presentation/widgets/chat_input_bar.dart';
import '../../../chats/presentation/widgets/chat_room_helpers.dart';
import '../../../chats/presentation/widgets/chat_wallpaper_painter.dart';
import '../../../chats/presentation/widgets/smart_reply_bar.dart';
import '../../domain/models/group_models.dart';
import '../providers/group_room_notifier.dart';
import '../widgets/group_message_bubble.dart';

/// Multilingual group chat room where each participant automatically reads
/// every message in their preferred language, with Smart Replies & Tanglish.
class GroupChatRoomScreen extends ConsumerWidget {
  const GroupChatRoomScreen({
    super.key,
    required this.groupId,
    this.initialGroup,
  });

  final String groupId;
  final ChatGroup? initialGroup;

  void _showSnack(BuildContext context, String text, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: isError ? AppColors.rose : null,
        ),
      );
  }

  void _showMembersSheet(BuildContext context, ChatGroup? group) {
    final members = group?.members ?? const <GroupMember>[];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${group?.name ?? 'Group'} · Members (${members.length})',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              if ((group?.description ?? '').isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(group!.description),
              ],
              const SizedBox(height: 12),
              for (final m in members)
                ListTile(
                  dense: true,
                  leading: const CircleAvatar(
                    radius: 16,
                    child: Icon(Icons.person_rounded, size: 18),
                  ),
                  title: Text(m.displayName),
                  subtitle: Text(
                    '${languageByCode(m.preferredLanguage).flag} '
                    'Reads in ${languageByCode(m.preferredLanguage).name}',
                  ),
                  trailing: m.role == 'admin'
                      ? const Chip(label: Text('Admin'))
                      : null,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onMessageLongPress(
    BuildContext context,
    GroupMessage message,
    GroupRoomNotifier notifier,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: const Text('Copy text'),
              onTap: () async {
                Navigator.of(ctx).pop();
                await Clipboard.setData(
                  ClipboardData(text: message.translatedText ?? message.content),
                );
                if (context.mounted) _showSnack(context, 'Message copied');
              },
            ),
            if (EnvConfig.hasGeminiKey)
              ListTile(
                leading: const Icon(Icons.auto_awesome_rounded),
                title: const Text('Smart AI Re-translate (Gemini)'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final ok = await notifier.smartAiRetranslate(message);
                  if (context.mounted) {
                    _showSnack(
                      context,
                      ok
                          ? 'Re-translated with Gemini AI'
                          : 'Smart AI unavailable',
                      isError: !ok,
                    );
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(groupRoomNotifierProvider(groupId));
    final notifier = ref.read(groupRoomNotifierProvider(groupId).notifier);
    final profile = ref.watch(authNotifierProvider.select((s) => s.profile));
    final currentUserId = profile?.id ?? '';
    final preferredLang = profile?.preferredLanguage ?? 'en';

    final group = state.group ?? initialGroup;
    final messages = state.messages;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final stickyDate = messages.isNotEmpty
        ? ChatDateChip.formatDayLabel(messages.first.createdAt)
        : null;
    final lastIncoming = messages.isNotEmpty &&
            messages.last.senderId != currentUserId &&
            messages.last.content.trim().isNotEmpty
        ? (messages.last.translatedText ?? messages.last.content)
        : null;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.brandGradient,
              ),
              child: const Icon(Icons.groups_rounded, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group?.name ?? 'Group Chat',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${group?.members.length ?? 0} members · Auto-translate ${group?.languageFlagsSummary ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.cyan,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Group info & member languages',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => _showMembersSheet(context, group),
          ),
        ],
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
                if (state.isLoading && messages.isEmpty)
                  const Center(child: CircularProgressIndicator())
                else
                  ListView.builder(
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
                          GroupMessageBubble(
                            message: msg,
                            isMine: isMine,
                            onLongPress: () =>
                                _onMessageLongPress(context, msg, notifier),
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
            onSelectReply: notifier.sendText,
          ),
          ChatInputBar(
            replyingTo: null,
            peerName: group?.name ?? 'Group',
            currentUserId: currentUserId,
            preferredLanguage: preferredLang,
            onCancelReply: () {},
            onTyping: () {},
            onOpenAttachments: null,
            onSendText: notifier.sendText,
            onSendVoiceNote: (_, _, _, transcript) async {
              if (transcript.trim().isNotEmpty) {
                await notifier.sendText('🎤 ${transcript.trim()}');
              } else {
                _showSnack(
                  context,
                  'Speak clearly while recording to send transcribed text in group',
                );
              }
            },
            onError: (msg) => _showSnack(context, msg, isError: true),
          ),
        ],
      ),
    );
  }
}
