import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'profile_model.dart';

// Provides the profile repository backed by supabase.
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(Supabase.instance.client);
});

// Loads the current authenticated user profile.
final currentProfileProvider = FutureProvider<UserProfile?>((ref) async {
  final user = Supabase.instance.client.auth.currentUser;
  if (user == null) {
    return null;
  }
  return ref.read(profileRepositoryProvider).fetchOrCreateProfile(user);
});

// Handles reading and updating user profile rows in supabase.
class ProfileRepository {
  ProfileRepository(this._client);

  final SupabaseClient _client;

  // Fetches the user profile or creates a default policyholder row if missing.
  Future<UserProfile> fetchOrCreateProfile(User user) async {
    final existing = await _client
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();

    if (existing != null) {
      return UserProfile.fromJson(existing);
    }

    final fallbackName = user.email?.split('@').first;
    final inserted = await _client
        .from('profiles')
        .upsert({
          'id': user.id,
          'role': 'assure',
          'display_name': fallbackName,
          'preferred_language': 'fr',
        })
        .select()
        .single();

    return UserProfile.fromJson(inserted);
  }

  // Updates editable profile fields for the authenticated policyholder.
  Future<UserProfile> updateProfile({
    required String userId,
    required String displayName,
    required String? phone,
    required String preferredLanguage,
  }) async {
    final updated = await _client
        .from('profiles')
        .update({
          'display_name': displayName.trim(),
          'phone': (phone == null || phone.trim().isEmpty) ? null : phone.trim(),
          'preferred_language': preferredLanguage,
        })
        .eq('id', userId)
        .select()
        .single();

    return UserProfile.fromJson(updated);
  }
}
