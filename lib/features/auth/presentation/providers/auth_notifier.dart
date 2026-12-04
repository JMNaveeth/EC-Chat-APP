import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/auth_repository.dart';
import '../../domain/models/user_profile.dart';
import 'auth_session_state.dart';

export 'auth_session_state.dart';

/// Manages auth lifecycle, user profile updates (preserving auth state on failure),
/// and online/offline presence synchronization.
class AuthNotifier extends Notifier<AuthSessionState> {
  StreamSubscription<AuthState>? _authSub;

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  @override
  AuthSessionState build() {
    _authSub?.cancel();
    final stream = _repo.onAuthStateChange;
    if (stream != null) {
      _authSub = stream.listen(_handleAuthEvent);
      ref.onDispose(() {
        _authSub?.cancel();
        _authSub = null;
      });
    }
    return const AuthSessionState(status: AuthStatus.initializing);
  }

  void _handleAuthEvent(AuthState authState) {
    if (state.isPreviewMode) return;
    switch (authState.event) {
      case AuthChangeEvent.signedIn:
      case AuthChangeEvent.tokenRefreshed:
      case AuthChangeEvent.userUpdated:
        final session = authState.session;
        if (session != null) {
          unawaited(_hydrateSession(session));
        }
      case AuthChangeEvent.signedOut:
        state = const AuthSessionState(status: AuthStatus.unauthenticated);
      default:
        break;
    }
  }

  Future<void> bootstrap() async {
    if (state.status != AuthStatus.initializing) return;
    final session = _repo.currentSession;
    if (session == null) {
      state = const AuthSessionState(status: AuthStatus.unauthenticated);
      return;
    }
    await _hydrateSession(session);
  }

  Future<void> _hydrateSession(Session session) async {
    try {
      final profile = await _repo.fetchProfile(session.user.id);
      final resolved = profile ?? _fallbackProfile(session.user);
      state = AuthSessionState(
        status: AuthStatus.authenticated,
        profile: resolved,
      );
      unawaited(_repo.updatePresence(userId: session.user.id, isOnline: true));
    } catch (_) {
      state = AuthSessionState(
        status: AuthStatus.authenticated,
        profile: _fallbackProfile(session.user),
      );
    }
  }

  UserProfile _fallbackProfile(User user) {
    final meta = user.userMetadata ?? const <String, dynamic>{};
    return UserProfile(
      id: user.id,
      profileId: 'EC-PENDING0',
      email: user.email ?? '',
      name: (meta['name'] as String?) ??
          (user.email?.split('@').first ?? 'EC User'),
      preferredLanguage: (meta['preferred_language'] as String?) ?? 'en',
      isOnline: true,
      lastSeen: DateTime.now(),
    );
  }

  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isBusy: true);
    try {
      final response = await _repo.signInWithEmail(
        email: email,
        password: password,
      );
      final session = response.session;
      if (session != null) {
        await _hydrateSession(session);
      } else {
        state = state.copyWith(isBusy: false);
      }
    } catch (_) {
      state = state.copyWith(isBusy: false);
      rethrow;
    }
  }

  /// Returns `true` when email confirmation is required before a session exists.
  Future<bool> signUpWithEmail({
    required String email,
    required String password,
    required String name,
    required String preferredLanguage,
  }) async {
    state = state.copyWith(isBusy: true);
    try {
      final response = await _repo.signUpWithEmail(
        email: email,
        password: password,
        name: name,
        preferredLanguage: preferredLanguage,
      );
      final session = response.session;
      if (session != null) {
        await _hydrateSession(session);
        return false;
      }
      state = state.copyWith(isBusy: false);
      return true;
    } catch (_) {
      state = state.copyWith(isBusy: false);
      rethrow;
    }
  }

  Future<void> signInWithGoogle() async {
    state = state.copyWith(isBusy: true);
    try {
      await _repo.signInWithGoogle();
    } finally {
      state = state.copyWith(isBusy: false);
    }
  }

  Future<void> resendConfirmationEmail(String email) {
    return _repo.resendConfirmationEmail(email);
  }

  Future<void> signOut() async {
    final userId = state.profile?.id;
    final wasPreview = state.isPreviewMode;
    if (userId != null && !wasPreview) {
      await _repo.updatePresence(userId: userId, isOnline: false);
    }
    if (!wasPreview) {
      await _repo.signOut();
    }
    state = const AuthSessionState(status: AuthStatus.unauthenticated);
  }

  /// Updates the active user's profile while strictly preserving [AuthStatus.authenticated]
  /// and existing [UserProfile] if the remote call fails.
  Future<void> updateProfile({
    String? name,
    String? preferredLanguage,
    String? profileImageUrl,
  }) async {
    final current = state.profile;
    if (current == null || state.status != AuthStatus.authenticated) return;

    state = state.copyWith(isBusy: true);
    try {
      if (state.isPreviewMode) {
        state = state.copyWith(
          isBusy: false,
          profile: current.copyWith(
            name: name?.trim(),
            preferredLanguage: preferredLanguage,
            profileImageUrl: profileImageUrl,
          ),
        );
        return;
      }
      final updated = await _repo.updateProfile(
        userId: current.id,
        name: name,
        preferredLanguage: preferredLanguage,
        profileImageUrl: profileImageUrl,
      );
      state = state.copyWith(isBusy: false, profile: updated);
    } catch (_) {
      state = state.copyWith(isBusy: false);
      rethrow;
    }
  }

  Future<void> uploadAndUpdateAvatar({
    required Uint8List bytes,
    required String fileExtension,
  }) async {
    final current = state.profile;
    if (current == null || state.status != AuthStatus.authenticated) return;
    if (state.isPreviewMode) {
      throw const AuthFailure(
        'Avatar upload requires a live Supabase configuration.',
      );
    }

    state = state.copyWith(isBusy: true);
    try {
      final url = await _repo.uploadAvatar(
        userId: current.id,
        bytes: bytes,
        fileExtension: fileExtension,
      );
      final updated = await _repo.updateProfile(
        userId: current.id,
        profileImageUrl: url,
      );
      state = state.copyWith(isBusy: false, profile: updated);
    } catch (_) {
      state = state.copyWith(isBusy: false);
      rethrow;
    }
  }

  Future<void> updatePresence({required bool isOnline}) async {
    final current = state.profile;
    if (current == null ||
        state.status != AuthStatus.authenticated ||
        state.isPreviewMode) {
      return;
    }
    await _repo.updatePresence(userId: current.id, isOnline: isOnline);
  }

  void signInPreview() {
    state = AuthSessionState(
      status: AuthStatus.authenticated,
      isPreviewMode: true,
      profile: UserProfile(
        id: 'preview-user',
        profileId: 'EC-PREVIEW1',
        email: 'preview@ecchat.app',
        name: 'Preview User',
        preferredLanguage: 'en',
        isOnline: true,
        lastSeen: DateTime.now(),
      ),
    );
  }
}

final authNotifierProvider = NotifierProvider<AuthNotifier, AuthSessionState>(
  AuthNotifier.new,
);

final authStatusProvider = Provider<AuthStatus>(
  (ref) => ref.watch(authNotifierProvider.select((s) => s.status)),
);
