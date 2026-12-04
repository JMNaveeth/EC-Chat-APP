import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../domain/models/chat_conversation.dart';
import '../providers/chat_list_notifier.dart';
import '../widgets/chat_list_shimmer.dart';
import '../widgets/message_status_tick.dart';

/// WhatsApp-style conversation list with shimmer loading, live search,
/// online emerald dot, delivery/read ticks, and unread count pills.
class ChatListScreen extends ConsumerWidget {
  const ChatListScreen({super.key});

  String _formatTime(DateTime utcTime) {
    final local = utcTime.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(local.year, local.month, local.day);
    final diffDays = today.difference(target).inDays;
    if (diffDays == 0) return DateFormat('HH:mm').format(local);
    if (diffDays == 1) return 'Yesterday';
    return DateFormat('dd/MM/yy').format(local);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(chatListNotifierProvider);
    final currentUserId =
        ref.watch(authNotifierProvider.select((s) => s.profile?.id)) ?? '';
    final filtered = state.filteredConversations;
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            onChanged: (q) =>
                ref.read(chatListNotifierProvider.notifier).setSearchQuery(q),
            decoration: const InputDecoration(
              hintText: 'Search chats or messages...',
              prefixIcon: Icon(Icons.search_rounded),
              isDense: true,
            ),
          ),
        ),
        Expanded(
          child: state.isLoading && state.conversations.isEmpty
              ? const ChatListShimmer()
              : RefreshIndicator(
                  onRefresh: () =>
                      ref.read(chatListNotifierProvider.notifier).refresh(),
                  child: filtered.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.all(24),
                          children: [
                            const SizedBox(height: 48),
                            GlassCard(
                              child: Column(
                                children: [
                                  const Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    size: 40,
                                    color: AppColors.cyan,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    state.searchQuery.isEmpty
                                        ? 'No Conversations Yet'
                                        : 'No Matches Found',
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    state.searchQuery.isEmpty
                                        ? 'Add friends in the Friends tab to start chatting.'
                                        : 'Try a different name or message keyword.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final convo = filtered[index];
                            return _ConversationTile(
                              convo: convo,
                              currentUserId: currentUserId,
                              timeLabel: _formatTime(convo.lastMessageAt),
                              onTap: () {
                                ref
                                    .read(chatListNotifierProvider.notifier)
                                    .markConversationRead(convo.peerId);
                                context.push(
                                  AppRoutes.chatRoomPath(convo.peerId),
                                  extra: convo,
                                );
                              },
                            );
                          },
                        ),
                ),
        ),
      ],
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.convo,
    required this.currentUserId,
    required this.timeLabel,
    required this.onTap,
  });

  final ChatConversation convo;
  final String currentUserId;
  final String timeLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLastMine = convo.lastMessageSenderId == currentUserId;

    return GlassCard(
      padding: EdgeInsets.zero,
      borderRadius: 18,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        onTap: onTap,
        leading: Stack(
          children: [
            CircleAvatar(
              radius: 25,
              backgroundColor: AppColors.indigo.withValues(alpha: 0.25),
              backgroundImage: convo.peerAvatarUrl != null &&
                      convo.peerAvatarUrl!.isNotEmpty
                  ? CachedNetworkImageProvider(convo.peerAvatarUrl!)
                  : null,
              child: convo.peerAvatarUrl == null || convo.peerAvatarUrl!.isEmpty
                  ? Text(
                      convo.initials,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.cyan,
                      ),
                    )
                  : null,
            ),
            if (convo.peerIsOnline)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 13,
                  height: 13,
                  decoration: BoxDecoration(
                    color: AppColors.emerald,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: theme.colorScheme.surface,
                      width: 2,
                    ),
                  ),
                ),
              ),
          ],
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                convo.peerName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              timeLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: convo.unreadCount > 0
                    ? AppColors.cyan
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight:
                    convo.unreadCount > 0 ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              if (isLastMine && convo.lastMessageId != null) ...[
                MessageStatusTick(status: convo.lastMessageStatus, size: 15),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Text(
                  convo.lastMessageText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (convo.unreadCount > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    gradient: AppColors.brandGradient,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${convo.unreadCount}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
