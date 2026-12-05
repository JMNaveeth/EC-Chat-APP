import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/uuid_v4.dart';
import '../../../../core/widgets/glass_card.dart';
import '../../domain/models/call_models.dart';
import '../providers/call_history_notifier.dart';

/// Call History tab displaying completed/missed/declined calls with Call Back buttons.
class CallsScreen extends ConsumerWidget {
  const CallsScreen({super.key});

  void _startCallBack(
    BuildContext context,
    CallHistoryRecord record,
    CallType type,
  ) {
    context.push(
      AppRoutes.call,
      extra: CallScreenArgs(
        callId: generateUuidV4(),
        peerId: record.peerId,
        peerName: record.peerName,
        peerAvatarUrl: record.peerAvatarUrl,
        peerLanguage: record.peerLanguage,
        callType: type,
        isOutgoing: true,
      ),
    );
  }

  String _formatDuration(int seconds) {
    if (seconds <= 0) return '0s';
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return mins > 0 ? '${mins}m ${secs}s' : '${secs}s';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(callHistoryNotifierProvider);
    final theme = Theme.of(context);

    if (state.isLoading && state.records.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(callHistoryNotifierProvider.notifier).refresh(),
      child: state.records.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 60),
                GlassCard(
                  child: Column(
                    children: [
                      const Icon(
                        Icons.videocam_outlined,
                        size: 42,
                        color: AppColors.emerald,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No Calls Yet',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Start a voice or video call from any chat room.',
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
              padding: const EdgeInsets.all(16),
              itemCount: state.records.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final record = state.records[index];
                final isNegative = record.status == CallStatus.missed ||
                    record.status == CallStatus.rejected ||
                    record.status == CallStatus.failed;
                final statusColor =
                    isNegative ? AppColors.rose : AppColors.emerald;
                final timeLabel = DateFormat('MMM d, HH:mm')
                    .format(record.startedAt.toLocal());

                return GlassCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 23,
                        backgroundColor: AppColors.indigo.withValues(alpha: 0.25),
                        backgroundImage: record.peerAvatarUrl != null &&
                                record.peerAvatarUrl!.isNotEmpty
                            ? CachedNetworkImageProvider(record.peerAvatarUrl!)
                            : null,
                        child: record.peerAvatarUrl == null ||
                                record.peerAvatarUrl!.isEmpty
                            ? Text(
                                record.peerName.isNotEmpty
                                    ? record.peerName[0].toUpperCase()
                                    : 'E',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.cyan,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              record.peerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Icon(
                                  record.isOutgoing
                                      ? Icons.call_made_rounded
                                      : Icons.call_received_rounded,
                                  size: 14,
                                  color: statusColor,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '${record.status.value} • $timeLabel'
                                    '${record.durationSeconds > 0 ? ' (${_formatDuration(record.durationSeconds)})' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Voice call back',
                        color: AppColors.emerald,
                        onPressed: () =>
                            _startCallBack(context, record, CallType.audio),
                        icon: const Icon(Icons.call_rounded),
                      ),
                      IconButton(
                        tooltip: 'Video call back',
                        color: AppColors.cyan,
                        onPressed: () =>
                            _startCallBack(context, record, CallType.video),
                        icon: const Icon(Icons.videocam_rounded),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
