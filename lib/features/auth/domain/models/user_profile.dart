/// Domain model representing an authenticated or friend user's profile.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.profileId,
    required this.email,
    required this.name,
    required this.preferredLanguage,
    this.profileImageUrl,
    this.isOnline = false,
    this.lastSeen,
  });

  final String id;
  final String profileId;
  final String email;
  final String name;
  final String preferredLanguage;
  final String? profileImageUrl;
  final bool isOnline;
  final DateTime? lastSeen;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final rawLastSeen = json['last_seen'] as String?;
    return UserProfile(
      id: (json['id'] as String?) ?? '',
      profileId: (json['profile_id'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      preferredLanguage: (json['preferred_language'] as String?) ?? 'en',
      profileImageUrl: json['profile_image_url'] as String?,
      isOnline: (json['is_online'] as bool?) ?? false,
      lastSeen: rawLastSeen != null ? DateTime.tryParse(rawLastSeen) : null,
    );
  }

  String get initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return email.isNotEmpty ? email[0].toUpperCase() : 'EC';
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  UserProfile copyWith({
    String? id,
    String? profileId,
    String? email,
    String? name,
    String? preferredLanguage,
    String? profileImageUrl,
    bool clearProfileImageUrl = false,
    bool? isOnline,
    DateTime? lastSeen,
  }) {
    return UserProfile(
      id: id ?? this.id,
      profileId: profileId ?? this.profileId,
      email: email ?? this.email,
      name: name ?? this.name,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      profileImageUrl: clearProfileImageUrl
          ? null
          : (profileImageUrl ?? this.profileImageUrl),
      isOnline: isOnline ?? this.isOnline,
      lastSeen: lastSeen ?? this.lastSeen,
    );
  }
}
