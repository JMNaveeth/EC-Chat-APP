import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../domain/models/group_models.dart';

/// List tile representing a multilingual [ChatGroup] with member language flags.
class GroupTile extends StatelessWidget {
  const GroupTile({
    super.key,
    required this.group,
    required this.timeLabel,
    required this.onTap,
  });

  final ChatGroup group;
  final String timeLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = group.lastMessageSenderName != null &&
            group.lastMessageSenderName!.isNotEmpty
        ? '${group.lastMessageSenderName}: ${group.lastMessageText}'
        : group.lastMessageText;

    return GlassCard(
      padding: EdgeInsets.zero,
      borderRadius: 18,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        onTap: onTap,
        leading: Container(
          width: 50,
          height: 50,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.brandGradient,
          ),
          child: const Icon(
            Icons.groups_rounded,
            color: Colors.white,
            size: 26,
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                group.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            if (group.languageFlagsSummary.isNotEmpty) ...[
              const SizedBox(width: 6),
              Text(
                group.languageFlagsSummary,
                style: const TextStyle(fontSize: 12),
              ),
            ],
            const SizedBox(width: 8),
            Text(
              timeLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: group.unreadCount > 0
                    ? AppColors.cyan
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight:
                    group.unreadCount > 0 ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (group.unreadCount > 0) ...[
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
                    '${group.unreadCount}',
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
