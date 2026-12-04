import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_languages.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../../auth/domain/models/user_profile.dart';
import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../../auth/presentation/widgets/profile_qr_modal.dart';
import '../../../chats/domain/models/chat_conversation.dart';
import '../providers/friends_notifier.dart';
import '../widgets/add_friend_sheet.dart';

/// Friends directory with batch-fetched profiles, QR connect, and Requests link.
class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(friendsNotifierProvider.notifier).refresh();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final friendsState = ref.watch(friendsNotifierProvider);
    final currentUser = ref.watch(authNotifierProvider.select((s) => s.profile));
    final pendingCount = friendsState.pendingIncomingCount;
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () => ref.read(friendsNotifierProvider.notifier).refresh(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => showAddFriendSheet(context),
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('Add / Scan QR'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () => context.push(AppRoutes.friendRequests),
                icon: Badge(
                  isLabelVisible: pendingCount > 0,
                  label: Text('$pendingCount'),
                  child: const Icon(Icons.mark_email_unread_outlined),
                ),
                label: const Text('Requests'),
              ),
              if (currentUser != null) ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'My QR Code',
                  onPressed: () => showProfileQrModal(context, currentUser),
                  icon: const Icon(Icons.qr_code_2_rounded),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          if (friendsState.errorMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                friendsState.errorMessage!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          if (friendsState.isLoading && friendsState.friends.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (friendsState.friends.isEmpty)
            GlassCard(
              child: Column(
                children: [
                  const Icon(
                    Icons.people_outline_rounded,
                    size: 42,
                    color: AppColors.cyan,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No Friends Yet',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tap "Add / Scan QR" to connect using an EC-XXXXXXXX ID or QR code.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            ...friendsState.friends.map(
              (friend) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _FriendCard(friend: friend),
              ),
            ),
        ],
      ),
    );
  }
}

class _FriendCard extends StatelessWidget {
  const _FriendCard({required this.friend});

  final UserProfile friend;

  @override
  Widget build(BuildContext context) {
    final lang = languageByCode(friend.preferredLanguage);
    final theme = Theme.of(context);

    return GlassCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push(
          AppRoutes.chatRoomPath(friend.id),
          extra: ChatConversation.fromPeer(friend),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
        children: [
          Stack(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: AppColors.indigo.withValues(alpha: 0.25),
                backgroundImage: friend.profileImageUrl != null &&
                        friend.profileImageUrl!.isNotEmpty
                    ? CachedNetworkImageProvider(friend.profileImageUrl!)
                    : null,
                child: friend.profileImageUrl == null ||
                        friend.profileImageUrl!.isEmpty
                    ? Text(friend.initials)
                    : null,
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: friend.isOnline
                        ? AppColors.emerald
                        : AppColors.darkTextMuted,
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
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  friend.name.isEmpty ? 'EC User' : friend.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${friend.profileId} • ${friend.isOnline ? 'Online' : 'Offline'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.indigo.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '${lang.flag} ${lang.code.toUpperCase()}',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
        ),
      ),
    );
  }
}
