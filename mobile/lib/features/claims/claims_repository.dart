import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'claim_models.dart';

// Provides the claims repository backed by supabase and edge functions.
final claimsRepositoryProvider = Provider<ClaimsRepository>((ref) {
  return ClaimsRepository(Supabase.instance.client);
});

// Loads a single claim with attachments, requests, and status history.
final claimDetailProvider =
    FutureProvider.family<ClaimModel?, String>((ref, claimId) async {
  return ref.read(claimsRepositoryProvider).fetchClaimDetail(claimId);
});

// Loads active claims summary for the home dashboard.
final homeClaimsSummaryProvider = FutureProvider<List<ClaimModel>>((ref) async {
  return ref.read(claimsRepositoryProvider).fetchClaimsPage(
        statusFilter: null,
        page: 0,
        pageSize: 5,
      );
});

// Handles claim queries, private attachment uploads, and edge function calls.
class ClaimsRepository {
  ClaimsRepository(this._client);

  final SupabaseClient _client;
  static const String bucketName = 'claim-attachments';

  // Fetches a paginated list of claims filtered by optional status.
  Future<List<ClaimModel>> fetchClaimsPage({
    String? statusFilter,
    required int page,
    int pageSize = 20,
  }) async {
    final from = page * pageSize;
    final to = from + pageSize - 1;

    var query = _client.from('claims').select();
    if (statusFilter != null && statusFilter.isNotEmpty) {
      query = query.eq('status', statusFilter);
    }

    final rows = await query
        .order('created_at', ascending: false)
        .range(from, to);

    return rows.map<ClaimModel>((row) => ClaimModel.fromJson(row)).toList();
  }

  // Fetches a single claim with its attachments, requests, and timeline.
  Future<ClaimModel?> fetchClaimDetail(String claimId) async {
    final row = await _client
        .from('claims')
        .select(
          '*, claim_attachments(*), claim_document_requests(*), claim_status_history(*)',
        )
        .eq('id', claimId)
        .maybeSingle();

    if (row == null) {
      return null;
    }
    return ClaimModel.fromJson(row);
  }

  // Uploads a validated file to the private claim-attachments bucket.
  Future<String> uploadClaimFile({
    required String folderKey,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('Utilisateur non authentifié.');
    }

    final sanitized = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final path = '${user.id}/$folderKey/${timestamp}_$sanitized';

    await _client.storage.from(bucketName).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );

    return path;
  }

  // Calls the submit-claim edge function with an idempotency key.
  Future<Map<String, dynamic>> submitClaim(Map<String, dynamic> payload) async {
    try {
      final response = await _client.functions.invoke(
        'submit-claim',
        body: payload,
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map && details['error'] != null) {
        throw StateError(details['error'].toString());
      }
      if (details is String && details.isNotEmpty) {
        try {
          final parsed = jsonDecode(details);
          if (parsed is Map && parsed['error'] != null) {
            throw StateError(parsed['error'].toString());
          }
        } catch (inner) {
          if (inner is StateError) {
            rethrow;
          }
        }
      }
      throw StateError(error.reasonPhrase ?? 'Erreur serveur (${error.status}).');
    }
  }

  // Calls the add-claim-complement edge function for post-submission files.
  Future<void> addClaimComplement(Map<String, dynamic> payload) async {
    await _client.functions.invoke(
      'add-claim-complement',
      body: payload,
    );
  }

  // Generates a five-minute signed url for private claim attachment preview.
  Future<String> createSignedAttachmentUrl(String filePath) {
    return _client.storage.from(bucketName).createSignedUrl(filePath, 300);
  }
}
