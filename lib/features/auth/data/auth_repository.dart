import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env_config.dart';
import '../domain/models/user_profile.dart';

/// User-facing exception thrown by [AuthRepository] operations.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Handles Supabase authentication, profile persistence, avatar uploads, and presence.
class AuthRepository {
  AuthRepository([this._injectedClient]);

  final SupabaseClient? _injectedClient;

  SupabaseClient? get _optionalClient {
    if (_injectedClient != null) return _injectedClient;
    if (!EnvConfig.isSupabaseConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  SupabaseClient get _client {
    final client = _optionalClient;
    if (client == null) {
      throw const AuthFailure(
        'Supabase is not configured. Provide SUPABASE_URL and SUPABASE_ANON_KEY.',
      );
    }
    return client;
  }

  Stream<AuthState>? get onAuthStateChange => _optionalClient?.auth.onAuthStateChange;

  Session? get currentSession => _optionalClient?.auth.currentSession;

  Future<UserProfile?> fetchProfile(String userId) async {
    try {
      final row = await _client
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();
      if (row == null) return null;
      return UserProfile.fromJson(row);
    } on AuthFailure {
      rethrow;
    } on PostgrestException catch (e) {
      throw AuthFailure(e.message);
    } catch (e) {
      throw AuthFailure('Unable to load profile: $e');
    }
  }

  Future<AuthResponse> signUpWithEmail({
    required String email,
    required String password,
    required String name,
    required String preferredLanguage,
  }) async {
    try {
      return await _client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'name': name.trim(),
          'preferred_language': preferredLanguage,
        },
      );
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    } on AuthFailure {
      rethrow;
    } catch (e) {
      throw AuthFailure('Sign up failed: $e');
    }
  }

  Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      return await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    } on AuthFailure {
      rethrow;
    } catch (e) {
      throw AuthFailure('Sign in failed: $e');
    }
  }

  Future<bool> signInWithGoogle({String? redirectTo}) async {
    try {
      return await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: redirectTo ?? (kIsWeb ? null : 'io.ecchat.app://login-callback'),
      );
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    } on AuthFailure {
      rethrow;
    } catch (e) {
      throw AuthFailure('Google sign-in failed: $e');
    }
  }

  Future<void> resendConfirmationEmail(String email) async {
    try {
      await _client.auth.resend(
        email: email.trim(),
        type: OtpType.signup,
      );
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    } on AuthFailure {
      rethrow;
    } catch (e) {
      throw AuthFailure('Could not resend confirmation email: $e');
    }
  }

  Future<void> signOut() async {
    try {
      await _optionalClient?.auth.signOut();
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    } catch (e) {
      throw AuthFailure('Sign out failed: $e');
    }
  }

  Future<UserProfile> updateProfile({
    required String userId,
    String? name,
    String? preferredLanguage,
    String? profileImageUrl,
  }) async {
    final updates = <String, dynamic>{};
    if (name != null) updates['name'] = name.trim();
    if (preferredLanguage != null) {
      updates['preferred_language'] = preferredLanguage.trim();
    }
    if (profileImageUrl != null) {
      updates['profile_image_url'] = profileImageUrl;
    }

    try {
      final row = await _client
          .from('profiles')
          .update(updates)
          .eq('id', userId)
          .select()
          .single();
      return UserProfile.fromJson(row);
    } on PostgrestException catch (e) {
      throw AuthFailure(e.message);
    } on AuthFailure {
      rethrow;
    } catch (e) {
      throw AuthFailure('Profile update failed: $e');
    }
  }

  Future<String> uploadAvatar({
    required String userId,
    required Uint8List bytes,
    required String fileExtension,
  }) async {
    final cleanExt = fileExtension.replaceAll('.', '').toLowerCase();
    final safeExt = cleanExt.isEmpty ? 'jpg' : cleanExt;
    final objectPath =
        'profile_images/$userId/avatar_${DateTime.now().millisecondsSinceEpoch}.$safeExt';
    final contentType = safeExt == 'png' ? 'image/png' : 'image/jpeg';

    try {
      await _client.storage.from('avatars').uploadBinary(
            objectPath,
            bytes,
            fileOptions: FileOptions(
              upsert: true,
              contentType: contentType,
            ),
          );
      return _client.storage.from('avatars').getPublicUrl(objectPath);
    } on StorageException catch (e) {
      throw AuthFailure(e.message);
    } on AuthFailure {
      rethrow;
    } catch (e) {
      throw AuthFailure('Avatar upload failed: $e');
    }
  }

  Future<void> updatePresence({
    required String userId,
    required bool isOnline,
  }) async {
    final client = _optionalClient;
    if (client == null) return;
    try {
      await client.from('profiles').update({
        'is_online': isOnline,
        'last_seen': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', userId);
    } catch (_) {
      // Presence updates are best-effort and must never crash lifecycle hooks.
    }
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(),
);
