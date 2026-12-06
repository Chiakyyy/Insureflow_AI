// Represents a vehicle owned by a policyholder.
class VehicleModel {
  const VehicleModel({
    required this.id,
    required this.ownerId,
    required this.plateNumber,
    required this.brand,
    required this.model,
    this.year,
    this.vin,
    required this.isArchived,
  });

  final String id;
  final String ownerId;
  final String plateNumber;
  final String brand;
  final String model;
  final int? year;
  final String? vin;
  final bool isArchived;

  // Builds a vehicle model from a supabase json map.
  factory VehicleModel.fromJson(Map<String, dynamic> json) {
    return VehicleModel(
      id: json['id'] as String,
      ownerId: json['owner_id'] as String,
      plateNumber: json['plate_number'] as String,
      brand: json['brand'] as String,
      model: json['model'] as String,
      year: json['year'] as int?,
      vin: json['vin'] as String?,
      isArchived: (json['is_archived'] as bool?) ?? false,
    );
  }

  // Returns a formatted summary label for cards and selectors.
  String get displayLabel => '$brand $model • $plateNumber';
}

// Represents an insurance policy linked to a vehicle.
class PolicyModel {
  const PolicyModel({
    required this.id,
    required this.ownerId,
    required this.vehicleId,
    required this.insurerName,
    required this.policyNumber,
    required this.startDate,
    required this.endDate,
    required this.coverages,
    this.deductibleAmount,
    required this.isVerified,
    required this.isArchived,
    this.vehicle,
    this.documents = const [],
  });

  final String id;
  final String ownerId;
  final String vehicleId;
  final String insurerName;
  final String policyNumber;
  final DateTime startDate;
  final DateTime endDate;
  final List<String> coverages;
  final double? deductibleAmount;
  final bool isVerified;
  final bool isArchived;
  final VehicleModel? vehicle;
  final List<PolicyDocumentModel> documents;

  // Builds a policy model from a supabase json map.
  factory PolicyModel.fromJson(Map<String, dynamic> json) {
    final vehicleJson = json['vehicles'] as Map<String, dynamic>?;
    final docsJson = json['policy_documents'] as List<dynamic>?;
    final rawCoverages = json['coverages'] as List<dynamic>? ?? const [];

    return PolicyModel(
      id: json['id'] as String,
      ownerId: json['owner_id'] as String,
      vehicleId: json['vehicle_id'] as String,
      insurerName: json['insurer_name'] as String,
      policyNumber: json['policy_number'] as String,
      startDate: DateTime.parse(json['start_date'] as String),
      endDate: DateTime.parse(json['end_date'] as String),
      coverages: rawCoverages.map((item) => item.toString()).toList(),
      deductibleAmount: (json['deductible_amount'] as num?)?.toDouble(),
      isVerified: (json['is_verified'] as bool?) ?? false,
      isArchived: (json['is_archived'] as bool?) ?? false,
      vehicle: vehicleJson != null ? VehicleModel.fromJson(vehicleJson) : null,
      documents: docsJson != null
          ? docsJson
              .map((doc) =>
                  PolicyDocumentModel.fromJson(doc as Map<String, dynamic>))
              .toList()
          : const [],
    );
  }

  // Returns active documents attached to this policy.
  List<PolicyDocumentModel> get activeDocuments =>
      documents.where((doc) => doc.isActive).toList();

  // Returns replaced historical documents attached to this policy.
  List<PolicyDocumentModel> get archivedDocuments =>
      documents.where((doc) => !doc.isActive).toList();
}

// Represents a private document attached to a policy or vehicle.
class PolicyDocumentModel {
  const PolicyDocumentModel({
    required this.id,
    required this.ownerId,
    this.vehicleId,
    this.policyId,
    required this.documentType,
    required this.filePath,
    required this.fileName,
    required this.mimeType,
    required this.fileSizeBytes,
    required this.verificationStatus,
    required this.isActive,
    this.replacedById,
    required this.createdAt,
  });

  final String id;
  final String ownerId;
  final String? vehicleId;
  final String? policyId;
  final String documentType;
  final String filePath;
  final String fileName;
  final String mimeType;
  final int fileSizeBytes;
  final String verificationStatus;
  final bool isActive;
  final String? replacedById;
  final DateTime createdAt;

  // Builds a policy document model from a supabase json map.
  factory PolicyDocumentModel.fromJson(Map<String, dynamic> json) {
    return PolicyDocumentModel(
      id: json['id'] as String,
      ownerId: json['owner_id'] as String,
      vehicleId: json['vehicle_id'] as String?,
      policyId: json['policy_id'] as String?,
      documentType: json['document_type'] as String,
      filePath: json['file_path'] as String,
      fileName: json['file_name'] as String,
      mimeType: json['mime_type'] as String,
      fileSizeBytes: json['file_size_bytes'] as int,
      verificationStatus:
          (json['verification_status'] as String?) ?? 'a_verifier',
      isActive: (json['is_active'] as bool?) ?? true,
      replacedById: json['replaced_by_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  // Returns true when the document is a pdf file.
  bool get isPdf => mimeType == 'application/pdf';
}
