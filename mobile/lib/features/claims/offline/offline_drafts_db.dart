import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../policies/policy_models.dart';

// Provides the per-account local sqlite database for drafts and read states.
final offlineDraftsDbProvider = Provider<OfflineDraftsDb>((ref) {
  return OfflineDraftsDb();
});

// Loads local sqlite diagnostic counts for the current authenticated user.
final sqliteDiagnosticsProvider = FutureProvider<
    ({int cachedPoliciesCount, int localDraftsCount, String? lastError})>(
  (ref) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      return (cachedPoliciesCount: 0, localDraftsCount: 0, lastError: null);
    }
    final db = ref.read(offlineDraftsDbProvider);
    final cached = await db.getCachedPolicies(user.id);
    final drafts = await db.fetchDrafts(user.id);
    return (
      cachedPoliciesCount: cached.length,
      localDraftsCount: drafts.length,
      lastError: db.lastError,
    );
  },
);

// Represents a local claim draft attachment stored in private app support.
class OfflineDraftAttachment {
  const OfflineDraftAttachment({
    required this.id,
    required this.draftId,
    required this.ownerId,
    required this.attachmentType,
    required this.localFilePath,
    required this.fileName,
    required this.mimeType,
    required this.fileSizeBytes,
  });

  final String id;
  final String draftId;
  final String ownerId;
  final String attachmentType;
  final String localFilePath;
  final String fileName;
  final String mimeType;
  final int fileSizeBytes;

  // Builds an attachment model from a sqlite row.
  factory OfflineDraftAttachment.fromMap(Map<String, dynamic> map) {
    return OfflineDraftAttachment(
      id: map['id'] as String,
      draftId: map['draft_id'] as String,
      ownerId: map['owner_id'] as String,
      attachmentType: map['attachment_type'] as String,
      localFilePath: map['local_file_path'] as String,
      fileName: map['file_name'] as String,
      mimeType: map['mime_type'] as String,
      fileSizeBytes: map['file_size_bytes'] as int,
    );
  }
}

// Represents a local claim draft scoped to a single authenticated account.
class OfflineClaimDraft {
  const OfflineClaimDraft({
    required this.id,
    required this.ownerId,
    required this.idempotencyKey,
    this.policyId,
    this.vehicleId,
    this.claimType,
    this.incidentAt,
    this.locationLabel,
    this.latitude,
    this.longitude,
    this.driverType,
    this.driverName,
    this.vehicleDrivable = true,
    this.initialNarrative,
    this.thirdPartyIdentified = false,
    this.thirdPartyInfo,
    this.witnessesInfo,
    this.reportType,
    this.syncStatus = 'non_envoye',
    this.lastError,
    required this.updatedAt,
    this.attachments = const [],
  });

  final String id;
  final String ownerId;
  final String idempotencyKey;
  final String? policyId;
  final String? vehicleId;
  final String? claimType;
  final String? incidentAt;
  final String? locationLabel;
  final double? latitude;
  final double? longitude;
  final String? driverType;
  final String? driverName;
  final bool vehicleDrivable;
  final String? initialNarrative;
  final bool thirdPartyIdentified;
  final Map<String, dynamic>? thirdPartyInfo;
  final String? witnessesInfo;
  final String? reportType;
  final String syncStatus;
  final String? lastError;
  final DateTime updatedAt;
  final List<OfflineDraftAttachment> attachments;

  // Builds a draft model from a sqlite row and its child attachments.
  factory OfflineClaimDraft.fromMap(
    Map<String, dynamic> map,
    List<OfflineDraftAttachment> attachments,
  ) {
    final thirdPartyRaw = map['third_party_json'] as String?;
    return OfflineClaimDraft(
      id: map['id'] as String,
      ownerId: map['owner_id'] as String,
      idempotencyKey: map['idempotency_key'] as String,
      policyId: map['policy_id'] as String?,
      vehicleId: map['vehicle_id'] as String?,
      claimType: map['claim_type'] as String?,
      incidentAt: map['incident_at'] as String?,
      locationLabel: map['location_label'] as String?,
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      driverType: map['driver_type'] as String?,
      driverName: map['driver_name'] as String?,
      vehicleDrivable: (map['vehicle_drivable'] as int? ?? 1) == 1,
      initialNarrative: map['initial_narrative'] as String?,
      thirdPartyIdentified: (map['third_party_identified'] as int? ?? 0) == 1,
      thirdPartyInfo: thirdPartyRaw != null
          ? Map<String, dynamic>.from(jsonDecode(thirdPartyRaw) as Map)
          : null,
      witnessesInfo: map['witnesses_info'] as String?,
      reportType: map['report_type'] as String?,
      syncStatus: (map['sync_status'] as String?) ?? 'non_envoye',
      lastError: map['last_error'] as String?,
      updatedAt: DateTime.parse(map['updated_at'] as String),
      attachments: attachments,
    );
  }

  // Returns a french label for the draft sync status.
  String get syncStatusLabel {
    switch (syncStatus) {
      case 'envoi':
        return 'Envoi en cours';
      case 'echec':
        return 'Échec';
      case 'transmis':
        return 'Transmis';
      default:
        return 'Non envoyé';
    }
  }
}

// Manages private per-account sqlite storage for offline drafts and read states.
class OfflineDraftsDb {
  Database? _db;
  String? lastError;

  // Opens or initializes the sqlite database in private app support storage.
  Future<Database> _getDb() async {
    if (_db != null) {
      return _db!;
    }

    final supportDir = await getApplicationSupportDirectory();
    final dbPath = p.join(supportDir.path, 'insureflow_offline.db');

    _db = await openDatabase(
      dbPath,
      version: 3,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onOpen: (db) async {
        await _createCachedPoliciesTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 3) {
          await _createCachedPoliciesTable(db);
        }
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE claim_drafts (
            id TEXT PRIMARY KEY,
            owner_id TEXT NOT NULL,
            idempotency_key TEXT NOT NULL,
            policy_id TEXT,
            vehicle_id TEXT,
            claim_type TEXT,
            incident_at TEXT,
            location_label TEXT,
            latitude REAL,
            longitude REAL,
            driver_type TEXT,
            driver_name TEXT,
            vehicle_drivable INTEGER,
            initial_narrative TEXT,
            third_party_identified INTEGER,
            third_party_json TEXT,
            witnesses_info TEXT,
            report_type TEXT,
            sync_status TEXT NOT NULL DEFAULT 'non_envoye',
            last_error TEXT,
            updated_at TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE claim_draft_attachments (
            id TEXT PRIMARY KEY,
            draft_id TEXT NOT NULL REFERENCES claim_drafts(id) ON DELETE CASCADE,
            owner_id TEXT NOT NULL,
            attachment_type TEXT NOT NULL,
            local_file_path TEXT NOT NULL,
            file_name TEXT NOT NULL,
            mime_type TEXT NOT NULL,
            file_size_bytes INTEGER NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE read_notifications (
            owner_id TEXT NOT NULL,
            notification_id TEXT NOT NULL,
            read_at TEXT NOT NULL,
            PRIMARY KEY (owner_id, notification_id)
          )
        ''');

        await _createCachedPoliciesTable(db);
      },
    );

    return _db!;
  }

  // Creates the per-account cached policies table for offline wizard step one.
  Future<void> _createCachedPoliciesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_policies (
        policy_id TEXT PRIMARY KEY,
        owner_id TEXT NOT NULL,
        vehicle_id TEXT NOT NULL,
        insurer_name TEXT NOT NULL,
        policy_number TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        coverages_json TEXT NOT NULL,
        deductible_amount REAL,
        is_archived INTEGER NOT NULL DEFAULT 0,
        plate_number TEXT NOT NULL,
        brand TEXT NOT NULL,
        model TEXT NOT NULL,
        year INTEGER,
        cached_at TEXT NOT NULL
      )
    ''');
  }

  // Copies attachment bytes into a private per-account draft directory.
  Future<String> savePrivateAttachmentBytes({
    required String ownerId,
    required String draftId,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final supportDir = await getApplicationSupportDirectory();
    final draftDir = Directory(
      p.join(supportDir.path, 'offline_drafts', ownerId, draftId),
    );
    if (!await draftDir.exists()) {
      await draftDir.create(recursive: true);
    }

    final sanitized = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final file = File(
      p.join(
        draftDir.path,
        '${DateTime.now().microsecondsSinceEpoch}_$sanitized',
      ),
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  // Upserts a claim draft and its attachment metadata for the active owner.
  Future<void> saveDraft({
    required OfflineClaimDraft draft,
    required List<OfflineDraftAttachment> attachments,
  }) async {
    final db = await _getDb();
    await db.transaction((txn) async {
      await txn.insert('claim_drafts', {
        'id': draft.id,
        'owner_id': draft.ownerId,
        'idempotency_key': draft.idempotencyKey,
        'policy_id': draft.policyId,
        'vehicle_id': draft.vehicleId,
        'claim_type': draft.claimType,
        'incident_at': draft.incidentAt,
        'location_label': draft.locationLabel,
        'latitude': draft.latitude,
        'longitude': draft.longitude,
        'driver_type': draft.driverType,
        'driver_name': draft.driverName,
        'vehicle_drivable': draft.vehicleDrivable ? 1 : 0,
        'initial_narrative': draft.initialNarrative,
        'third_party_identified': draft.thirdPartyIdentified ? 1 : 0,
        'third_party_json': draft.thirdPartyInfo != null
            ? jsonEncode(draft.thirdPartyInfo)
            : null,
        'witnesses_info': draft.witnessesInfo,
        'report_type': draft.reportType,
        'sync_status': draft.syncStatus,
        'last_error': draft.lastError,
        'updated_at': draft.updatedAt.toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      await txn.delete(
        'claim_draft_attachments',
        where: 'draft_id = ? AND owner_id = ?',
        whereArgs: [draft.id, draft.ownerId],
      );

      for (final att in attachments) {
        await txn.insert('claim_draft_attachments', {
          'id': att.id,
          'draft_id': draft.id,
          'owner_id': draft.ownerId,
          'attachment_type': att.attachmentType,
          'local_file_path': att.localFilePath,
          'file_name': att.fileName,
          'mime_type': att.mimeType,
          'file_size_bytes': att.fileSizeBytes,
        });
      }
    });
  }

  // Fetches all drafts belonging strictly to the given owner.
  Future<List<OfflineClaimDraft>> fetchDrafts(String ownerId) async {
    final db = await _getDb();
    final draftRows = await db.query(
      'claim_drafts',
      where: 'owner_id = ?',
      whereArgs: [ownerId],
      orderBy: 'updated_at DESC',
    );

    final results = <OfflineClaimDraft>[];
    for (final row in draftRows) {
      final draftId = row['id'] as String;
      final attRows = await db.query(
        'claim_draft_attachments',
        where: 'draft_id = ? AND owner_id = ?',
        whereArgs: [draftId, ownerId],
      );
      final attachments = attRows.map(OfflineDraftAttachment.fromMap).toList();
      results.add(OfflineClaimDraft.fromMap(row, attachments));
    }
    return results;
  }

  // Fetches a single draft by id for the given owner.
  Future<OfflineClaimDraft?> fetchDraftById(
    String ownerId,
    String draftId,
  ) async {
    final db = await _getDb();
    final rows = await db.query(
      'claim_drafts',
      where: 'id = ? AND owner_id = ?',
      whereArgs: [draftId, ownerId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    final attRows = await db.query(
      'claim_draft_attachments',
      where: 'draft_id = ? AND owner_id = ?',
      whereArgs: [draftId, ownerId],
    );
    return OfflineClaimDraft.fromMap(
      rows.first,
      attRows.map(OfflineDraftAttachment.fromMap).toList(),
    );
  }

  // Updates the sync status and optional error message of a draft.
  Future<void> updateSyncStatus(
    String ownerId,
    String draftId,
    String status, {
    String? lastError,
  }) async {
    final db = await _getDb();
    await db.update(
      'claim_drafts',
      {
        'sync_status': status,
        'last_error': lastError,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ? AND owner_id = ?',
      whereArgs: [draftId, ownerId],
    );
  }

  // Deletes a draft row and its private temporary files.
  Future<void> deleteDraft(String ownerId, String draftId) async {
    final db = await _getDb();
    await db.delete(
      'claim_drafts',
      where: 'id = ? AND owner_id = ?',
      whereArgs: [draftId, ownerId],
    );

    final supportDir = await getApplicationSupportDirectory();
    final draftDir = Directory(
      p.join(supportDir.path, 'offline_drafts', ownerId, draftId),
    );
    if (await draftDir.exists()) {
      await draftDir.delete(recursive: true);
    }
  }

  // Returns true if the given owner has any unsent local drafts.
  Future<bool> hasUnsentDrafts(String ownerId) async {
    final db = await _getDb();
    final rows = await db.query(
      'claim_drafts',
      columns: ['id'],
      where: 'owner_id = ? AND sync_status != ?',
      whereArgs: [ownerId, 'transmis'],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  // Purges all local drafts and private files for the given owner.
  Future<void> purgeOwnerDrafts(String ownerId) async {
    final db = await _getDb();
    await db.delete(
      'claim_drafts',
      where: 'owner_id = ?',
      whereArgs: [ownerId],
    );

    final supportDir = await getApplicationSupportDirectory();
    final ownerDir = Directory(
      p.join(supportDir.path, 'offline_drafts', ownerId),
    );
    if (await ownerDir.exists()) {
      await ownerDir.delete(recursive: true);
    }
  }

  // Marks one or more notification ids as read for the given owner.
  Future<void> markNotificationsRead(
    String ownerId,
    List<String> notificationIds,
  ) async {
    if (notificationIds.isEmpty) {
      return;
    }
    final db = await _getDb();
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      for (final id in notificationIds) {
        await txn.insert('read_notifications', {
          'owner_id': ownerId,
          'notification_id': id,
          'read_at': now,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
  }

  // Returns the set of read notification ids for the given owner.
  Future<Set<String>> fetchReadNotificationIds(String ownerId) async {
    final db = await _getDb();
    final rows = await db.query(
      'read_notifications',
      columns: ['notification_id'],
      where: 'owner_id = ?',
      whereArgs: [ownerId],
    );
    return rows.map((row) => row['notification_id'] as String).toSet();
  }

  // Replaces cached active policies for the given owner inside a transaction.
  Future<void> replaceCachedPolicies(
    String ownerId,
    List<PolicyModel> policies,
  ) async {
    try {
      final db = await _getDb();
      final now = DateTime.now().toUtc().toIso8601String();
      await db.transaction((txn) async {
        await txn.delete(
          'cached_policies',
          where: 'owner_id = ?',
          whereArgs: [ownerId],
        );
        for (final policy in policies) {
          await txn.insert('cached_policies', {
            'policy_id': policy.id,
            'owner_id': ownerId,
            'vehicle_id': policy.vehicleId,
            'insurer_name': policy.insurerName,
            'policy_number': policy.policyNumber,
            'start_date': policy.startDate.toIso8601String().split('T').first,
            'end_date': policy.endDate.toIso8601String().split('T').first,
            'coverages_json': jsonEncode(policy.coverages),
            'deductible_amount': policy.deductibleAmount,
            'is_archived': policy.isArchived ? 1 : 0,
            'plate_number': policy.vehicle?.plateNumber ?? '',
            'brand': policy.vehicle?.brand ?? '',
            'model': policy.vehicle?.model ?? '',
            'year': policy.vehicle?.year,
            'cached_at': now,
          });
        }
      });
    } catch (error) {
      lastError = error.toString();
      debugPrint('Failed to replace cached policies: $error');
      rethrow;
    }
  }

  // Returns non-archived cached policies and vehicles for the given owner.
  Future<List<PolicyModel>> getCachedPolicies(String ownerId) async {
    try {
      final db = await _getDb();
      final now = DateTime.now();
      final todayIso =
          '${now.year.toString().padLeft(4, '0')}-'
          '${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}';
      final rows = await db.query(
        'cached_policies',
        where: 'owner_id = ? AND is_archived = 0 AND end_date >= ?',
        whereArgs: [ownerId, todayIso],
        orderBy: 'end_date ASC',
      );

      return rows.map((row) {
        final coveragesRaw =
            jsonDecode(row['coverages_json'] as String) as List<dynamic>;
        return PolicyModel(
          id: row['policy_id'] as String,
          ownerId: row['owner_id'] as String,
          vehicleId: row['vehicle_id'] as String,
          insurerName: row['insurer_name'] as String,
          policyNumber: row['policy_number'] as String,
          startDate: DateTime.parse(row['start_date'] as String),
          endDate: DateTime.parse(row['end_date'] as String),
          coverages: coveragesRaw.map((e) => e.toString()).toList(),
          deductibleAmount: (row['deductible_amount'] as num?)?.toDouble(),
          isVerified: false,
          isArchived: false,
          vehicle: VehicleModel(
            id: row['vehicle_id'] as String,
            ownerId: row['owner_id'] as String,
            plateNumber: row['plate_number'] as String,
            brand: row['brand'] as String,
            model: row['model'] as String,
            year: row['year'] as int?,
            isArchived: false,
          ),
        );
      }).toList();
    } catch (error) {
      lastError = error.toString();
      debugPrint('Failed to read cached policies: $error');
      rethrow;
    }
  }

  // Deletes cached policy rows for the given owner on sign-out.
  Future<void> clearCachedPolicies(String ownerId) async {
    final db = await _getDb();
    await db.delete(
      'cached_policies',
      where: 'owner_id = ?',
      whereArgs: [ownerId],
    );
  }
}
