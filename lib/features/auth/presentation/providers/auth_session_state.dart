import '../../domain/models/user_profile.dart';

/// Authentication lifecycle state used by GoRouter guards.
enum AuthStatus {
  initializing,
  unauthenticated,
  authenticated,
}

/// Immutable session state holding auth status and active [UserProfile].
class AuthSessionState {
  const AuthSessionState({
    required this.status,
    this.profile,
    this.isBusy = false,
    this.isPreviewMode = false,
  });

  final AuthStatus status;
  final UserProfile? profile;
  final bool isBusy;
  final bool isPreviewMode;

  AuthSessionState copyWith({
    AuthStatus? status,
    UserProfile? profile,
    bool clearProfile = false,
    bool? isBusy,
    bool? isPreviewMode,
  }) {
    return AuthSessionState(
      status: status ?? this.status,
      profile: clearProfile ? null : (profile ?? this.profile),
      isBusy: isBusy ?? this.isBusy,
      isPreviewMode: isPreviewMode ?? this.isPreviewMode,
    );
  }
}
