// Represents a user profile row from the public profiles table.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.role,
    required this.preferredLanguage,
    this.displayName,
    this.phone,
  });

  final String id;
  final String role;
  final String? displayName;
  final String? phone;
  final String preferredLanguage;

  // Builds a profile instance from a supabase json map.
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      role: (json['role'] as String?) ?? 'assure',
      displayName: json['display_name'] as String?,
      phone: json['phone'] as String?,
      preferredLanguage: (json['preferred_language'] as String?) ?? 'fr',
    );
  }

  // Returns true when the account belongs to back-office staff.
  bool get isStaff => role == 'gestionnaire' || role == 'admin';
}
