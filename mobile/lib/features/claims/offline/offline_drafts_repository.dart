import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/network/internet_check_service.dart';
import '../claims_repository.dart';
import 'offline_drafts_db.dart';

// Loads all local claim drafts for the currently authenticated user.
final offlineDraftsProvider =
    FutureProvider<List<OfflineClaimDraft>>((ref) async {
  final user = Supabase.instance.client.auth.currentUser;
  if (user == null) {
    return const [];
  }
  return ref.read(offlineDraftsDbProvider).fetchDrafts(user.id);
});

// Provides explicit user-triggered synchronization for offline claim drafts.
final offlineDraftsSyncProvider = Provider<OfflineDraftsSyncService>((ref) {
  return OfflineDraftsSyncService(ref);
});

// Uploads queued draft files and submits the claim idempotently.
class OfflineDraftsSyncService {
  OfflineDraftsSyncService(this._ref);

  final Ref _ref;

  // Sends a local draft to the server and deletes it only on success.
  Future<Map<String, dynamic>> sendDraftNow(OfflineClaimDraft draft) async {
    final hasNet =
        await _ref.read(internetCheckServiceProvider).hasInternetAccess();
    if (!hasNet) {
      throw StateError('Réseau indisponible. Brouillon conservé localement.');
    }

    final db = _ref.read(offlineDraftsDbProvider);
    final claimsRepo = _ref.read(claimsRepositoryProvider);

    await db.updateSyncStatus(draft.ownerId, draft.id, 'envoi');

    try {
      final uploaded = <Map<String, dynamic>>[];
      for (final att in draft.attachments) {
        final file = File(att.localFilePath);
        if (!await file.exists()) {
          throw StateError('Fichier local introuvable.');
        }
        final bytes = await file.readAsBytes();
        final path = await claimsRepo.uploadClaimFile(
          folderKey: draft.idempotencyKey,
          fileName: att.fileName,
          bytes: bytes,
          mimeType: att.mimeType,
        );
        uploaded.add({
          'attachment_type': att.attachmentType,
          'file_path': path,
          'file_name': att.fileName,
          'mime_type': att.mimeType,
          'file_size_bytes': bytes.length,
        });
      }

      final result = await claimsRepo.submitClaim({
        'idempotency_key': draft.idempotencyKey,
        'policy_id': draft.policyId,
        'vehicle_id': draft.vehicleId,
        'claim_type': draft.claimType ?? 'materiel',
        'incident_at': draft.incidentAt ??
            DateTime.now().subtract(const Duration(minutes: 1)).toUtc().toIso8601String(),
        'location_label': draft.locationLabel ?? '',
        'latitude': draft.latitude,
        'longitude': draft.longitude,
        'driver_type': draft.driverType ?? 'assure',
        'driver_name': draft.driverName,
        'vehicle_drivable': draft.vehicleDrivable,
        'initial_narrative': draft.initialNarrative ?? '',
        'third_party_identified': draft.thirdPartyIdentified,
        'third_party_info': draft.thirdPartyInfo,
        'witnesses_info': draft.witnessesInfo,
        'report_type': draft.reportType ?? 'aucun',
        'missing_documents': const [],
        'attachments': uploaded,
      });

      if (result['reference'] != null) {
        await db.updateSyncStatus(draft.ownerId, draft.id, 'transmis');
        await db.deleteDraft(draft.ownerId, draft.id);
      }

      _ref.invalidate(offlineDraftsProvider);
      _ref.invalidate(homeClaimsSummaryProvider);
      return result;
    } catch (error) {
      await db.updateSyncStatus(
        draft.ownerId,
        draft.id,
        'echec',
        lastError: error is StateError ? error.message : 'Erreur réseau.',
      );
      _ref.invalidate(offlineDraftsProvider);
      rethrow;
    }
  }
}
