import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/providers/auth_notifier.dart';
import '../../features/calls/data/call_signaling_service.dart';
import '../../features/calls/domain/models/call_models.dart';
import '../../features/calls/presentation/providers/call_history_notifier.dart';
import '../../features/calls/presentation/providers/incoming_call_guard_provider.dart';
import '../../features/calls/presentation/widgets/incoming_call_dialog.dart';
import '../router/app_router.dart';
import '../theme/app_colors.dart';

/// Main authenticated navigation shell hosting the 4 feature tabs and the
/// global duplicate-guarded incoming call listener.
class HomeShellScreen extends ConsumerWidget {
  const HomeShellScreen({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  static const List<String> _tabTitles = [
    'Chats',
    'Friends',
    'Calls',
    'Translate',
  ];

  Future<void> _presentIncomingCall(
    BuildContext context,
    WidgetRef ref,
    IncomingCallInvite invite,
  ) async {
    final guard = ref.read(incomingCallGuardProvider.notifier);
    guard.markDialogVisible(true);

    final accepted = await showIncomingCallDialog(context, invite: invite);
    guard.clearInvite();

    if (!context.mounted) return;
    if (accepted == true) {
      context.push(
        AppRoutes.call,
        extra: CallScreenArgs(
          callId: invite.callId,
          peerId: invite.callerId,
          peerName: invite.callerName,
          peerAvatarUrl: invite.callerAvatarUrl,
          peerLanguage: invite.callerLanguage,
          callType: invite.callType,
          isOutgoing: false,
          incomingInvite: invite,
        ),
      );
    } else if (accepted == false) {
      final userId = ref.read(authNotifierProvider).profile?.id ?? '';
      unawaited(
        ref.read(callSignalingServiceProvider).sendSignal(
              targetUserId: invite.callerId,
              type: CallSignalType.callEnded,
              payload: {'call_id': invite.callId},
            ),
      );
      if (userId.isNotEmpty) {
        unawaited(
          ref.read(callHistoryNotifierProvider.notifier).recordCall(
                CallHistoryRecord(
                  id: invite.callId,
                  callerId: invite.callerId,
                  calleeId: userId,
                  peerId: invite.callerId,
                  peerName: invite.callerName,
                  peerAvatarUrl: invite.callerAvatarUrl,
                  peerLanguage: invite.callerLanguage,
                  callType: invite.callType,
                  status: CallStatus.rejected,
                  startedAt: invite.createdAt,
                  endedAt: DateTime.now().toUtc(),
                  isOutgoing: false,
                ),
              ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentIndex = navigationShell.currentIndex;
    final title = _tabTitles[currentIndex.clamp(0, _tabTitles.length - 1)];
    final profile = ref.watch(authNotifierProvider.select((s) => s.profile));

    ref.listen<IncomingCallGuardState>(incomingCallGuardProvider, (_, next) {
      final invite = next.pendingInvite;
      if (invite != null && !next.isDialogVisible && next.activeCallId == null) {
        Future.microtask(() {
          if (context.mounted) {
            _presentIncomingCall(context, ref, invite);
          }
        });
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (profile != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton(
                tooltip: 'Profile & Settings',
                onPressed: () => context.push(AppRoutes.profile),
                icon: Hero(
                  tag: 'profile-avatar-${profile.id}',
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: AppColors.indigo.withValues(alpha: 0.25),
                    backgroundImage: profile.profileImageUrl != null &&
                            profile.profileImageUrl!.isNotEmpty
                        ? CachedNetworkImageProvider(profile.profileImageUrl!)
                        : null,
                    child: profile.profileImageUrl == null ||
                            profile.profileImageUrl!.isEmpty
                        ? Text(
                            profile.initials,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.cyan,
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == currentIndex,
          );
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline_rounded),
            selectedIcon: Icon(Icons.chat_bubble_rounded),
            label: 'Chats',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            selectedIcon: Icon(Icons.people_rounded),
            label: 'Friends',
          ),
          NavigationDestination(
            icon: Icon(Icons.videocam_outlined),
            selectedIcon: Icon(Icons.videocam_rounded),
            label: 'Calls',
          ),
          NavigationDestination(
            icon: Icon(Icons.translate_rounded),
            selectedIcon: Icon(Icons.g_translate_rounded),
            label: 'Translate',
          ),
        ],
      ),
    );
  }
}
