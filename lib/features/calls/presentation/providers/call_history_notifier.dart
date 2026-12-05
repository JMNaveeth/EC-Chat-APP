import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_notifier.dart';
import '../../data/call_history_repository.dart';
import '../../domain/models/call_models.dart';

/// State for the Call History tab.
class CallHistoryState {
  const CallHistoryState({
    this.records = const [],
    this.isLoading = false,
  });

  final List<CallHistoryRecord> records;
  final bool isLoading;

  CallHistoryState copyWith({
    List<CallHistoryRecord>? records,
    bool? isLoading,
  }) {
    return CallHistoryState(
      records: records ?? this.records,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

/// Manages local-first call history with Supabase sync and sample preview data.
class CallHistoryNotifier extends Notifier<CallHistoryState> {
  CallHistoryRepository get _repo => ref.read(callHistoryRepositoryProvider);

  @override
  CallHistoryState build() {
    final auth = ref.watch(authNotifierProvider);
    final userId = auth.profile?.id;
    if (userId == null) return const CallHistoryState();
    if (auth.isPreviewMode) {
      return CallHistoryState(records: _previewHistory(userId));
    }
    Future.microtask(() => _bootstrap(userId));
    return const CallHistoryState(isLoading: true);
  }

  Future<void> _bootstrap(String userId) async {
    final local = await _repo.loadLocalCallHistory();
    if (local.isNotEmpty) {
      state = state.copyWith(records: local, isLoading: false);
    }
    await refresh();
  }

  Future<void> refresh() async {
    final auth = ref.read(authNotifierProvider);
    final userId = auth.profile?.id;
    if (userId == null) return;
    if (auth.isPreviewMode) {
      state = state.copyWith(records: _previewHistory(userId), isLoading: false);
      return;
    }
    final synced = await _repo.syncCallHistory(userId);
    state = state.copyWith(records: synced, isLoading: false);
  }

  Future<void> recordCall(CallHistoryRecord record) async {
    final isPreview = ref.read(authNotifierProvider).isPreviewMode;
    await _repo.saveCallRecord(record, isPreviewMode: isPreview);
    final updated = [
      record,
      ...state.records.where((r) => r.id != record.id),
    ]..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    state = state.copyWith(records: updated);
  }

  List<CallHistoryRecord> _previewHistory(String userId) {
    final now = DateTime.now().toUtc();
    return [
      CallHistoryRecord(
        id: 'preview-call-1',
        callerId: userId,
        calleeId: 'preview-peer-1',
        peerId: 'preview-peer-1',
        peerName: 'Arjun Kumar',
        peerLanguage: 'ta',
        callType: CallType.video,
        status: CallStatus.completed,
        startedAt: now.subtract(const Duration(hours: 2)),
        durationSeconds: 185,
        isOutgoing: true,
      ),
      CallHistoryRecord(
        id: 'preview-call-2',
        callerId: 'preview-peer-2',
        calleeId: userId,
        peerId: 'preview-peer-2',
        peerName: 'Aiko Tanaka',
        peerLanguage: 'ja',
        callType: CallType.audio,
        status: CallStatus.missed,
        startedAt: now.subtract(const Duration(days: 1)),
        durationSeconds: 0,
        isOutgoing: false,
      ),
    ];
  }
}

final callHistoryNotifierProvider =
    NotifierProvider<CallHistoryNotifier, CallHistoryState>(
  CallHistoryNotifier.new,
);
