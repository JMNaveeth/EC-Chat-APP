import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../../groups/presentation/providers/groups_notifier.dart';
import '../../../groups/presentation/widgets/create_group_sheet.dart';
import '../../../groups/presentation/widgets/group_tile.dart';
import '../providers/chat_list_notifier.dart';
import '../widgets/chat_list_shimmer.dart';
import '../widgets/conversation_tile.dart';

/// WhatsApp-style conversation list uniting Multilingual Groups and 1:1 Chats
/// with shimmer loading, live search, online emerald dots, and unread counts.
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
    final groupsState = ref.watch(groupsNotifierProvider);
    final currentUserId =
        ref.watch(authNotifierProvider.select((s) => s.profile?.id)) ?? '';

    final filteredConvos = state.filteredConversations;
    final filteredGroups = groupsState.filtered(state.searchQuery);
    final isEmptyAll = filteredConvos.isEmpty && filteredGroups.isEmpty;
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (q) => ref
                      .read(chatListNotifierProvider.notifier)
                      .setSearchQuery(q),
                  decoration: const InputDecoration(
                    hintText: 'Search chats, groups, or messages...',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: () async {
                  final created = await showCreateGroupSheet(context);
                  if (created != null && context.mounted) {
                    context.push(
                      AppRoutes.groupRoomPath(created.id),
                      extra: created,
                    );
                  }
                },
                icon: const Icon(Icons.group_add_rounded, size: 18),
                label: const Text('Group'),
              ),
            ],
          ),
        ),
        Expanded(
          child: state.isLoading && isEmptyAll
              ? const ChatListShimmer()
              : RefreshIndicator(
                  onRefresh: () => Future.wait([
                    ref.read(chatListNotifierProvider.notifier).refresh(),
                    ref.read(groupsNotifierProvider.notifier).refresh(),
                  ]),
                  child: isEmptyAll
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
                                        ? 'Add friends in the Friends tab or tap Group above.'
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
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          children: [
                            if (filteredGroups.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  'Groups · Auto-Translate',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: AppColors.cyan,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              for (final group in filteredGroups) ...[
                                GroupTile(
                                  group: group,
                                  timeLabel: _formatTime(group.lastMessageAt),
                                  onTap: () {
                                    ref
                                        .read(groupsNotifierProvider.notifier)
                                        .markGroupRead(group.id);
                                    context.push(
                                      AppRoutes.groupRoomPath(group.id),
                                      extra: group,
                                    );
                                  },
                                ),
                                const SizedBox(height: 10),
                              ],
                              if (filteredConvos.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 4,
                                    bottom: 8,
                                  ),
                                  child: Text(
                                    'Direct Chats',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                            for (final convo in filteredConvos) ...[
                              ConversationTile(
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
                              ),
                              const SizedBox(height: 10),
                            ],
                          ],
                        ),
                ),
        ),
      ],
    );
  }
}
