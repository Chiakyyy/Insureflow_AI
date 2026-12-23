import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/network/internet_check_service.dart';
import '../claims/offline/offline_drafts_db.dart';
import 'policy_document_service.dart';
import 'policy_models.dart';
import 'policy_status_helper.dart';

// Provides the policies repository backed by supabase.
final policiesRepositoryProvider = Provider<PoliciesRepository>((ref) {
  return PoliciesRepository(
    Supabase.instance.client,
    ref.read(offlineDraftsDbProvider),
    ref.read(internetCheckServiceProvider),
  );
});

// Provides the private document upload and signed-url service.
final policyDocumentServiceProvider = Provider<PolicyDocumentService>((ref) {
  return PolicyDocumentService(Supabase.instance.client);
});

// Loads active vehicles owned by the current policyholder.
final activeVehiclesProvider = FutureProvider<List<VehicleModel>>((ref) async {
  return ref.read(policiesRepositoryProvider).fetchActiveVehicles();
});

// Loads a single policy with its vehicle and documents.
final policyDetailProvider = FutureProvider.family<PolicyModel?, String>((
  ref,
  policyId,
) async {
  return ref.read(policiesRepositoryProvider).fetchPolicyDetail(policyId);
});

// Loads active policies to compute home dashboard expiry alerts.
final homePolicyAlertsProvider = FutureProvider<HomePolicySummary>((ref) async {
  final policies = await ref
      .read(policiesRepositoryProvider)
      .fetchPoliciesPage(archived: false, page: 0, pageSize: 50);
  final alerts = policies.where((policy) {
    final info = evaluatePolicyExpiry(
      startDate: policy.startDate,
      endDate: policy.endDate,
    );
    return info.state != PolicyExpiryState.active;
  }).toList();

  return HomePolicySummary(
    activeCount: policies.length,
    expiringOrExpired: alerts,
  );
});

// Summarizes active contract counts and expiry alerts for the home screen.
class HomePolicySummary {
  const HomePolicySummary({
    required this.activeCount,
    required this.expiringOrExpired,
  });

  final int activeCount;
  final List<PolicyModel> expiringOrExpired;
}

// Handles crud, pagination, and archiving for vehicles and policies.
class PoliciesRepository {
  PoliciesRepository(this._client, this._offlineDb, this._internetCheck);

  final SupabaseClient _client;
  final OfflineDraftsDb _offlineDb;
  final InternetCheckService _internetCheck;

  // Checks reachability first, then fetches online or falls back to sqlite.
  Future<({List<PolicyModel> policies, bool fromOfflineCache})>
  fetchActivePoliciesWithOfflineFallback() async {
    final user = _client.auth.currentUser;
    final hasNet = await _internetCheck.hasInternetAccess();
    if (!hasNet && user != null) {
      final cached = await _offlineDb.getCachedPolicies(user.id);
      return (policies: cached, fromOfflineCache: true);
    }

    try {
      final online = await fetchPoliciesPage(
        archived: false,
        page: 0,
        pageSize: 50,
      );
      if (user != null) {
        await _offlineDb.replaceCachedPolicies(user.id, online);
      }
      return (policies: online, fromOfflineCache: false);
    } catch (_) {
      if (user != null) {
        final cached = await _offlineDb.getCachedPolicies(user.id);
        if (cached.isNotEmpty) {
          return (policies: cached, fromOfflineCache: true);
        }
      }
      rethrow;
    }
  }

  // Fetches active vehicles ordered by most recently created.
  Future<List<VehicleModel>> fetchActiveVehicles() async {
    final rows = await _client
        .from('vehicles')
        .select()
        .eq('is_archived', false)
        .order('created_at', ascending: false);

    return rows.map<VehicleModel>((row) => VehicleModel.fromJson(row)).toList();
  }

  // Fetches a paginated list of active or archived policies.
  Future<List<PolicyModel>> fetchPoliciesPage({
    required bool archived,
    required int page,
    int pageSize = 20,
  }) async {
    final from = page * pageSize;
    final to = from + pageSize - 1;
    final todayIso = localTodayIso();

    var query = _client
        .from('policies')
        .select('*, vehicles(*), policy_documents(*)');

    if (archived) {
      query = query.or('is_archived.eq.true,end_date.lt.$todayIso');
    } else {
      query = query.eq('is_archived', false).gte('end_date', todayIso);
    }

    final rows = await query
        .order('end_date', ascending: true)
        .range(from, to);

    return rows.map<PolicyModel>((row) => PolicyModel.fromJson(row)).toList();
  }

  // Fetches a single policy with its linked vehicle and documents.
  Future<PolicyModel?> fetchPolicyDetail(String policyId) async {
    final row = await _client
        .from('policies')
        .select('*, vehicles(*), policy_documents(*)')
        .eq('id', policyId)
        .maybeSingle();

    if (row == null) {
      return null;
    }
    return PolicyModel.fromJson(row);
  }

  // Creates a new vehicle owned by the current user.
  Future<VehicleModel> createVehicle({
    required String plateNumber,
    required String brand,
    required String model,
    int? year,
    String? vin,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('Utilisateur non authentifié.');
    }

    final inserted = await _client
        .from('vehicles')
        .insert({
          'owner_id': user.id,
          'plate_number': plateNumber.trim(),
          'brand': brand.trim(),
          'model': model.trim(),
          'year': year,
          'vin': (vin == null || vin.trim().isEmpty) ? null : vin.trim(),
        })
        .select()
        .single();

    return VehicleModel.fromJson(inserted);
  }

  // Creates or updates an insurance policy.
  Future<PolicyModel> upsertPolicy({
    String? policyId,
    required String vehicleId,
    required String insurerName,
    required String policyNumber,
    required DateTime startDate,
    required DateTime endDate,
    required List<String> coverages,
    double? deductibleAmount,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('Utilisateur non authentifié.');
    }

    final payload = {
      'owner_id': user.id,
      'vehicle_id': vehicleId,
      'insurer_name': insurerName.trim(),
      'policy_number': policyNumber.trim(),
      'start_date': startDate.toIso8601String().split('T').first,
      'end_date': endDate.toIso8601String().split('T').first,
      'coverages': coverages,
      'deductible_amount': deductibleAmount,
    };

    final Map<String, dynamic> row;
    if (policyId == null) {
      row = await _client
          .from('policies')
          .insert(payload)
          .select('*, vehicles(*), policy_documents(*)')
          .single();
    } else {
      row = await _client
          .from('policies')
          .update(payload)
          .eq('id', policyId)
          .select('*, vehicles(*), policy_documents(*)')
          .single();
    }

    return PolicyModel.fromJson(row);
  }

  // Archives a policy instead of deleting it to preserve history.
  Future<void> archivePolicy(String policyId) async {
    await _client
        .from('policies')
        .update({'is_archived': true})
        .eq('id', policyId);
  }
}
