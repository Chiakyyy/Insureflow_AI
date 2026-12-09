import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import '../../policies/policy_document_service.dart';

// Provides the scanner image service for preparing and cleaning up scan files.
final scannerImageServiceProvider = Provider<ScannerImageService>((ref) {
  final service = ScannerImageService();
  ref.onDispose(service.cleanupTempFiles);
  return service;
});

// Holds the untouched original proof bytes alongside the temporary ocr file.
class PreparedScanImages {
  const PreparedScanImages({
    required this.originalBytes,
    required this.originalFileName,
    required this.originalMimeType,
    required this.workingFile,
  });

  final Uint8List originalBytes;
  final String originalFileName;
  final String originalMimeType;
  final File workingFile;
}

// Separates original proof preservation from temporary ocr preprocessing.
class ScannerImageService {
  static const int maxProofBytes = 5242880;
  static const int maxOcrDimension = 1600;
  final List<File> _tempFiles = [];

  // Validates the original proof and creates a rotated compressed copy for ocr.
  Future<PreparedScanImages> prepareScanImages({
    required Uint8List originalBytes,
    required String originalFileName,
    int rotationQuarterTurns = 0,
  }) async {
    if (originalBytes.isEmpty) {
      throw const FormatException('Le fichier image est vide.');
    }
    if (originalBytes.length > maxProofBytes) {
      throw const FormatException(
        'Le fichier original dépasse la limite de 5 Mo.',
      );
    }

    final mimeType =
        PolicyDocumentService.detectMimeType(originalBytes) ?? 'image/jpeg';
    final workingFile = await _buildWorkingCopy(
      originalBytes: originalBytes,
      rotationQuarterTurns: rotationQuarterTurns,
    );

    return PreparedScanImages(
      originalBytes: originalBytes,
      originalFileName: originalFileName,
      originalMimeType: mimeType,
      workingFile: workingFile,
    );
  }

  // Generates a resized and rotated jpeg working copy in system temp storage.
  Future<File> _buildWorkingCopy({
    required Uint8List originalBytes,
    required int rotationQuarterTurns,
  }) async {
    final decoded = img.decodeImage(originalBytes);
    if (decoded == null) {
      throw const FormatException('Impossible de décoder l’image sélectionnée.');
    }

    var processed = img.bakeOrientation(decoded);
    final normalizedTurns = ((rotationQuarterTurns % 4) + 4) % 4;
    if (normalizedTurns != 0) {
      processed = img.copyRotate(processed, angle: normalizedTurns * 90);
    }

    if (processed.width > maxOcrDimension ||
        processed.height > maxOcrDimension) {
      if (processed.width >= processed.height) {
        processed = img.copyResize(processed, width: maxOcrDimension);
      } else {
        processed = img.copyResize(processed, height: maxOcrDimension);
      }
    }

    final encoded = img.encodeJpg(processed, quality: 85);
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final tempFile = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}insureflow_ocr_$timestamp.jpg',
    );
    await tempFile.writeAsBytes(encoded, flush: true);
    _tempFiles.add(tempFile);
    return tempFile;
  }

  // Deletes all temporary working files created during scanning.
  Future<void> cleanupTempFiles() async {
    for (final file in List<File>.from(_tempFiles)) {
      try {
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {
        // Ignores cleanup errors for already deleted temporary files.
      }
    }
    _tempFiles.clear();
  }
}
