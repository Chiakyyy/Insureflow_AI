// Represents a declared claim and its related timeline and attachments.
class ClaimModel {
  const ClaimModel({
    required this.id,
    required this.reference,
    required this.ownerId,
    required this.vehicleId,
    required this.policyId,
    required this.claimType,
    required this.status,
    required this.incidentAt,
    required this.locationLabel,
    required this.driverType,
    this.driverName,
    required this.vehicleDrivable,
    required this.initialNarrative,
    required this.thirdPartyIdentified,
    this.thirdPartyInfo,
    this.witnessesInfo,
    required this.reportType,
    required this.isOutOfPolicyDates,
    required this.missingDocuments,
    this.decisionReason,
    required this.submittedAt,
    this.attachments = const [],
    this.documentRequests = const [],
    this.statusHistory = const [],
  });

  final String id;
  final String reference;
  final String ownerId;
  final String vehicleId;
  final String policyId;
  final String claimType;
  final String status;
  final DateTime incidentAt;
  final String locationLabel;
  final String driverType;
  final String? driverName;
  final bool vehicleDrivable;
  final String initialNarrative;
  final bool thirdPartyIdentified;
  final Map<String, dynamic>? thirdPartyInfo;
  final String? witnessesInfo;
  final String reportType;
  final bool isOutOfPolicyDates;
  final List<String> missingDocuments;
  final String? decisionReason;
  final DateTime submittedAt;
  final List<ClaimAttachmentModel> attachments;
  final List<ClaimDocumentRequestModel> documentRequests;
  final List<ClaimStatusHistoryModel> statusHistory;

  // Builds a claim model from a supabase json map.
  factory ClaimModel.fromJson(Map<String, dynamic> json) {
    final attachmentsJson = json['claim_attachments'] as List<dynamic>?;
    final requestsJson = json['claim_document_requests'] as List<dynamic>?;
    final historyJson = json['claim_status_history'] as List<dynamic>?;
    final missingRaw = json['missing_documents'] as List<dynamic>? ?? const [];

    return ClaimModel(
      id: json['id'] as String,
      reference: json['reference'] as String,
      ownerId: json['owner_id'] as String,
      vehicleId: json['vehicle_id'] as String,
      policyId: json['policy_id'] as String,
      claimType: json['claim_type'] as String,
      status: json['status'] as String,
      incidentAt: DateTime.parse(json['incident_at'] as String),
      locationLabel: json['location_label'] as String,
      driverType: json['driver_type'] as String,
      driverName: json['driver_name'] as String?,
      vehicleDrivable: (json['vehicle_drivable'] as bool?) ?? true,
      initialNarrative: json['initial_narrative'] as String,
      thirdPartyIdentified: (json['third_party_identified'] as bool?) ?? false,
      thirdPartyInfo: json['third_party_info'] as Map<String, dynamic>?,
      witnessesInfo: json['witnesses_info'] as String?,
      reportType: (json['report_type'] as String?) ?? 'aucun',
      isOutOfPolicyDates: (json['is_out_of_policy_dates'] as bool?) ?? false,
      missingDocuments: missingRaw.map((item) => item.toString()).toList(),
      decisionReason: json['decision_reason'] as String?,
      submittedAt: DateTime.parse(json['submitted_at'] as String),
      attachments: attachmentsJson != null
          ? attachmentsJson
              .map(
                (item) =>
                    ClaimAttachmentModel.fromJson(item as Map<String, dynamic>),
              )
              .toList()
          : const [],
      documentRequests: requestsJson != null
          ? requestsJson
              .map(
                (item) => ClaimDocumentRequestModel.fromJson(
                  item as Map<String, dynamic>,
                ),
              )
              .toList()
          : const [],
      statusHistory: historyJson != null
          ? historyJson
              .map(
                (item) => ClaimStatusHistoryModel.fromJson(
                  item as Map<String, dynamic>,
                ),
              )
              .toList()
          : const [],
    );
  }

  // Returns a french display label for the current claim status.
  String get statusLabel {
    switch (status) {
      case 'declare':
        return 'Déclaré';
      case 'en_verification':
        return 'En vérification';
      case 'pieces_complementaires':
        return 'Pièces demandées';
      case 'expertise':
        return 'Expertise';
      case 'decision_en_cours':
        return 'Décision en cours';
      case 'accepte_simulation':
        return 'Accepté (simulation)';
      case 'refuse_simulation':
        return 'Refusé (simulation)';
      case 'cloture':
        return 'Clôturé';
      default:
        return status;
    }
  }
}

// Represents an attachment uploaded for a claim.
class ClaimAttachmentModel {
  const ClaimAttachmentModel({
    required this.id,
    required this.attachmentType,
    required this.filePath,
    required this.fileName,
    required this.mimeType,
    required this.fileSizeBytes,
    required this.isComplement,
    required this.createdAt,
  });

  final String id;
  final String attachmentType;
  final String filePath;
  final String fileName;
  final String mimeType;
  final int fileSizeBytes;
  final bool isComplement;
  final DateTime createdAt;

  // Builds an attachment model from a supabase json map.
  factory ClaimAttachmentModel.fromJson(Map<String, dynamic> json) {
    return ClaimAttachmentModel(
      id: json['id'] as String,
      attachmentType: json['attachment_type'] as String,
      filePath: json['file_path'] as String,
      fileName: json['file_name'] as String,
      mimeType: json['mime_type'] as String,
      fileSizeBytes: json['file_size_bytes'] as int,
      isComplement: (json['is_complement'] as bool?) ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

// Represents a pending or resolved document request from a handler.
class ClaimDocumentRequestModel {
  const ClaimDocumentRequestModel({
    required this.id,
    required this.documentType,
    required this.comment,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String documentType;
  final String comment;
  final String status;
  final DateTime createdAt;

  // Builds a document request model from a supabase json map.
  factory ClaimDocumentRequestModel.fromJson(Map<String, dynamic> json) {
    return ClaimDocumentRequestModel(
      id: json['id'] as String,
      documentType: json['document_type'] as String,
      comment: json['comment'] as String,
      status: json['status'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

// Represents a single chronological status transition on a claim.
class ClaimStatusHistoryModel {
  const ClaimStatusHistoryModel({
    required this.id,
    required this.actorRole,
    this.fromStatus,
    required this.toStatus,
    this.reason,
    required this.createdAt,
  });

  final String id;
  final String actorRole;
  final String? fromStatus;
  final String toStatus;
  final String? reason;
  final DateTime createdAt;

  // Builds a status history model from a supabase json map.
  factory ClaimStatusHistoryModel.fromJson(Map<String, dynamic> json) {
    return ClaimStatusHistoryModel(
      id: json['id'] as String,
      actorRole: json['actor_role'] as String,
      fromStatus: json['from_status'] as String?,
      toStatus: json['to_status'] as String,
      reason: json['reason'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}
