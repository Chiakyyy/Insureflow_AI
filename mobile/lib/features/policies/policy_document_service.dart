import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'policy_models.dart';

// Holds a validated local file ready for private storage upload.
class PickedPolicyFile {
  const PickedPolicyFile({
    required this.fileName,
    required this.bytes,
    required this.mimeType,
  });

  final String fileName;
  final Uint8List bytes;
  final String mimeType;
}

// Handles picking, magic-byte validation, uploading, and signed-url previews.
class PolicyDocumentService {
  PolicyDocumentService(this._client);

  final SupabaseClient _client;
  static const int maxFileSizeBytes = 5242880;
  static const String bucketName = 'policy-documents';

  // Picks a pdf or image file and validates its size and magic bytes.
  Future<PickedPolicyFile?> pickAndValidateFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
    );

    if (files.isEmpty) {
      return null;
    }

    final file = files.first;
    final bytes =
        file.path != null ? await File(file.path!).readAsBytes() : null;
    if (bytes == null || bytes.isEmpty) {
      throw const FormatException('Impossible de lire le fichier sélectionné.');
    }

    if (bytes.length > maxFileSizeBytes) {
      throw const FormatException(
        'Le fichier dépasse la limite autorisée de 5 Mo.',
      );
    }

    final detectedMime = detectMimeType(bytes);
    if (detectedMime == null) {
      throw const FormatException(
        'Format de fichier non pris en charge. Utilisez PDF, JPEG, PNG ou WebP.',
      );
    }

    return PickedPolicyFile(
      fileName: file.name,
      bytes: bytes,
      mimeType: detectedMime,
    );
  }

  // Inspects leading file bytes to verify supported pdf and image formats.
  static String? detectMimeType(Uint8List bytes) {
    if (bytes.length >= 5 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46 &&
        bytes[4] == 0x2D) {
      return 'application/pdf';
    }

    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }

    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }

    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }

    return null;
  }

  // Uploads a validated file to private storage and records metadata in postgres.
  Future<PolicyDocumentModel> uploadDocument({
    required PickedPolicyFile file,
    required String policyId,
    required String vehicleId,
    required String documentType,
    String? replacingDocumentId,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('Utilisateur non authentifié.');
    }

    final sanitizedName =
        file.fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final storagePath = '${user.id}/$policyId/${timestamp}_$sanitizedName';

    await _client.storage.from(bucketName).uploadBinary(
          storagePath,
          file.bytes,
          fileOptions: FileOptions(contentType: file.mimeType, upsert: false),
        );

    try {
      final inserted = await _client
          .from('policy_documents')
          .insert({
            'owner_id': user.id,
            'vehicle_id': vehicleId,
            'policy_id': policyId,
            'document_type': documentType,
            'file_path': storagePath,
            'file_name': file.fileName,
            'mime_type': file.mimeType,
            'file_size_bytes': file.bytes.length,
            'verification_status': 'a_verifier',
            'is_active': true,
          })
          .select()
          .single();

      final newDoc = PolicyDocumentModel.fromJson(inserted);

      if (replacingDocumentId != null) {
        await _client
            .from('policy_documents')
            .update({
              'is_active': false,
              'verification_status': 'a_remplacer',
              'replaced_by_id': newDoc.id,
            })
            .eq('id', replacingDocumentId)
            .eq('owner_id', user.id);
      }

      return newDoc;
    } catch (error) {
      await _client.storage.from(bucketName).remove([storagePath]);
      rethrow;
    }
  }

  // Generates a five-minute signed url for private document preview.
  Future<String> createSignedPreviewUrl(String filePath) {
    return _client.storage.from(bucketName).createSignedUrl(filePath, 300);
  }
}
