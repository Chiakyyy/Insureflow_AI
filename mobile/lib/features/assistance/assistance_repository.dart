import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'assistance_models.dart';

// Provides the assistance partners repository with short-lived caching.
final assistanceRepositoryProvider = Provider<AssistanceRepository>((ref) {
  return AssistanceRepository(Supabase.instance.client);
});

// Holds the loaded partner list and whether it came from offline cache.
class PartnersFetchResult {
  const PartnersFetchResult({
    required this.partners,
    required this.fromStaleCache,
  });

  final List<AssistancePartner> partners;
  final bool fromStaleCache;
}

// Fetches active assistance partners with a five-minute in-memory cache.
class AssistanceRepository {
  AssistanceRepository(this._client);

  final SupabaseClient _client;
  static const Duration _cacheTtl = Duration(minutes: 5);

  List<AssistancePartner>? _cachedPartners;
  DateTime? _cachedAt;

  // Returns active partners, falling back to the last loaded list offline.
  Future<PartnersFetchResult> fetchActivePartners({
    bool forceRefresh = false,
  }) async {
    final now = DateTime.now();
    if (!forceRefresh &&
        _cachedPartners != null &&
        _cachedAt != null &&
        now.difference(_cachedAt!) < _cacheTtl) {
      return PartnersFetchResult(
        partners: _cachedPartners!,
        fromStaleCache: false,
      );
    }

    try {
      final rows = await _client
          .from('assistance_partners')
          .select()
          .eq('is_active', true)
          .order('name', ascending: true);

      final partners = rows
          .map<AssistancePartner>((row) => AssistancePartner.fromJson(row))
          .toList();
      _cachedPartners = partners;
      _cachedAt = now;
      return PartnersFetchResult(partners: partners, fromStaleCache: false);
    } catch (_) {
      if (_cachedPartners != null) {
        return PartnersFetchResult(
          partners: _cachedPartners!,
          fromStaleCache: true,
        );
      }
      rethrow;
    }
  }
}
