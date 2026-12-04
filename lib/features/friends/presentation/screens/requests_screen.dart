import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_languages.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../domain/models/friend_request_item.dart';
import '../providers/friends_notifier.dart';

/// Displays Incoming & Outgoing pending friend requests with Accept/Decline/Cancel.
class RequestsScreen extends ConsumerStatefulWidget {
  const RequestsScreen({super.key});

  @override
  ConsumerState<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends ConsumerState<RequestsScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(friendsNotifierProvider.notifier).refresh();
      }
    });
  }

  Future<void> _handleAction(
    Future<void> Function() action,
    String successMessage,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(error.toString()),
            backgroundColor: AppColors.rose,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(friendsNotifierProvider);
    final incoming = state.incomingRequests;
    final outgoing = state.outgoingRequests;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Friend Requests'),
          bottom: TabBar(
            tabs: [
              Tab(text: 'Incoming (${incoming.length})'),
              Tab(text: 'Outgoing (${outgoing.length})'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _RequestList(
              items: incoming,
              isBusy: state.isActionBusy,
              emptyText: 'No incoming friend requests.',
              onRefresh: () =>
                  ref.read(friendsNotifierProvider.notifier).refresh(),
              onAccept: (item) => _handleAction(
                () => ref
                    .read(friendsNotifierProvider.notifier)
                    .acceptRequest(item),
                'Friend request accepted!',
              ),
              onDecline: (item) => _handleAction(
                () => ref
                    .read(friendsNotifierProvider.notifier)
                    .declineRequest(item.id),
                'Friend request declined.',
              ),
            ),
            _RequestList(
              items: outgoing,
              isBusy: state.isActionBusy,
              emptyText: 'No outgoing friend requests.',
              onRefresh: () =>
                  ref.read(friendsNotifierProvider.notifier).refresh(),
              onCancel: (item) => _handleAction(
                () => ref
                    .read(friendsNotifierProvider.notifier)
                    .cancelRequest(item.id),
                'Friend request cancelled.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestList extends StatelessWidget {
  const _RequestList({
    required this.items,
    required this.isBusy,
    required this.emptyText,
    required this.onRefresh,
    this.onAccept,
    this.onDecline,
    this.onCancel,
  });

  final List<FriendRequestItem> items;
  final bool isBusy;
  final String emptyText;
  final Future<void> Function() onRefresh;
  final void Function(FriendRequestItem)? onAccept;
  final void Function(FriendRequestItem)? onDecline;
  final void Function(FriendRequestItem)? onCancel;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          children: [
            const SizedBox(height: 120),
            Center(
              child: Text(
                emptyText,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final item = items[index];
          final user = item.otherUser;
          final lang = languageByCode(user?.preferredLanguage ?? 'en');
          final name = (user?.name.isNotEmpty ?? false)
              ? user!.name
              : (user?.profileId ?? 'EC User');

          return GlassCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.indigo.withValues(alpha: 0.25),
                  backgroundImage: user?.profileImageUrl != null &&
                          user!.profileImageUrl!.isNotEmpty
                      ? CachedNetworkImageProvider(user.profileImageUrl!)
                      : null,
                  child: user?.profileImageUrl == null ||
                          user!.profileImageUrl!.isEmpty
                      ? Text(user?.initials ?? 'EC')
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${user?.profileId ?? ''} • ${lang.flag} ${lang.name}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
                if (item.direction == FriendRequestDirection.incoming) ...[
                  IconButton(
                    tooltip: 'Decline',
                    color: AppColors.rose,
                    onPressed: isBusy ? null : () => onDecline?.call(item),
                    icon: const Icon(Icons.close_rounded),
                  ),
                  FilledButton(
                    onPressed: isBusy ? null : () => onAccept?.call(item),
                    child: const Text('Accept'),
                  ),
                ] else
                  OutlinedButton(
                    onPressed: isBusy ? null : () => onCancel?.call(item),
                    child: const Text('Cancel'),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
