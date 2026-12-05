import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../domain/models/chat_conversation.dart';
import 'message_status_tick.dart';

/// Glassmorphic conversation row showing avatar, online dot, status tick,
/// message preview, timestamp, and unread pill.
class ConversationTile extends StatelessWidget {
  const ConversationTile({
    super.key,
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
