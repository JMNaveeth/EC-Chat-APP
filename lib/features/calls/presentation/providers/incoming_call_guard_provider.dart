import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../data/call_signaling_service.dart';
import '../../data/push_notification_service.dart';
import '../../domain/models/call_models.dart';

/// Shared state preventing duplicate incoming call dialogs across the app.
class IncomingCallGuardState {
  const IncomingCallGuardState({
    this.pendingInvite,
    this.isDialogVisible = false,
    this.activeCallId,
  });

  final IncomingCallInvite? pendingInvite;
  final bool isDialogVisible;
  final String? activeCallId;

  IncomingCallGuardState copyWith({
    IncomingCallInvite? pendingInvite,
    bool clearInvite = false,
    bool? isDialogVisible,
    String? activeCallId,
    bool clearActiveCallId = false,
  }) {
    return IncomingCallGuardState(
      pendingInvite:
          clearInvite ? null : (pendingInvite ?? this.pendingInvite),
      isDialogVisible: isDialogVisible ?? this.isDialogVisible,
      activeCallId:
          clearActiveCallId ? null : (activeCallId ?? this.activeCallId),
    );
  }
}

/// Global listener on `calls:<currentUserId>` with duplicate-dialog guard.
class IncomingCallGuardNotifier extends Notifier<IncomingCallGuardState> {
  StreamSubscription<CallSignalEvent>? _sub;

  @override
  IncomingCallGuardState build() {
    final signaling = ref.read(callSignalingServiceProvider);
    final pushService = ref.read(pushNotificationServiceProvider);
    final auth = ref.watch(authNotifierProvider);
    final userId = auth.profile?.id;

    ref.onDispose(() {
      _sub?.cancel();
      _sub = null;
    });

    if (userId != null && !auth.isPreviewMode) {
      unawaited(signaling.listenForUser(userId));
      _sub?.cancel();
      _sub = signaling.events.listen((event) {
        if (event.type == CallSignalType.callUser) {
          final invite = IncomingCallInvite.fromPayload(event.payload);
          if (invite.callId.isNotEmpty) {
            final accepted = receiveInvite(invite);
            if (accepted) {
              unawaited(pushService.showIncomingCallKit(invite));
            }
          }
        } else if (event.type == CallSignalType.callEnded) {
          final endedCallId = event.payload['call_id'] as String?;
          if (endedCallId != null &&
              endedCallId == state.pendingInvite?.callId) {
            unawaited(pushService.endCallKit(endedCallId));
            clearInvite();
          }
        }
      });
    }

    return const IncomingCallGuardState();
  }

  /// Returns `true` if accepted into [pendingInvite]; `false` if suppressed
  /// because another dialog or call is already active.
  bool receiveInvite(IncomingCallInvite invite) {
    if (state.activeCallId != null ||
        state.isDialogVisible ||
        state.pendingInvite != null) {
      return false;
    }
    state = state.copyWith(pendingInvite: invite);
    return true;
  }

  void markDialogVisible(bool visible) {
    state = state.copyWith(isDialogVisible: visible);
  }

  void setActiveCallId(String? callId) {
    state = callId == null
        ? state.copyWith(clearActiveCallId: true)
        : state.copyWith(activeCallId: callId);
  }

  void clearInvite() {
    state = state.copyWith(clearInvite: true, isDialogVisible: false);
  }
}

final incomingCallGuardProvider =
    NotifierProvider<IncomingCallGuardNotifier, IncomingCallGuardState>(
  IncomingCallGuardNotifier.new,
);
