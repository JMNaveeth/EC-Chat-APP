import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/config/env_config.dart';

/// Authentication lifecycle state for routing guards.
enum AuthStatus {
  initializing,
  unauthenticated,
  authenticated,
}

/// Manages the application's authentication state and session bootstrap.
class AuthStateNotifier extends Notifier<AuthStatus> {
  @override
  AuthStatus build() => AuthStatus.initializing;

  /// Resolves the initial session state from Supabase if configured.
  Future<void> bootstrap() async {
    if (state != AuthStatus.initializing) {
      return;
    }

    if (!EnvConfig.isSupabaseConfigured) {
      state = AuthStatus.unauthenticated;
      return;
    }

    try {
      final session = Supabase.instance.client.auth.currentSession;
      state = session != null
          ? AuthStatus.authenticated
          : AuthStatus.unauthenticated;
    } catch (_) {
      state = AuthStatus.unauthenticated;
    }
  }

  /// Preview sign-in used by the Step 1 placeholder login screen.
  void signInPreview() {
    state = AuthStatus.authenticated;
  }

  /// Transitions the session back to unauthenticated.
  Future<void> signOut() async {
    if (EnvConfig.isSupabaseConfigured) {
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {
        // Ignore if Supabase client was not initialized in test/preview mode.
      }
    }
    state = AuthStatus.unauthenticated;
  }
}

final authStateProvider = NotifierProvider<AuthStateNotifier, AuthStatus>(
  AuthStateNotifier.new,
);
