import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

// Provides the on-device ocr and deterministic field extraction service.
final ocrExtractionServiceProvider = Provider<OcrExtractionService>((ref) {
  return OcrExtractionService();
});

// Holds extracted fields and raw text from an on-device ocr scan.
class OcrExtractionResult {
  const OcrExtractionResult({
    required this.documentType,
    required this.rawText,
    this.statusMessage,
    this.plateNumber,
    this.vin,
    this.year,
    this.brand,
    this.model,
    this.insurerName,
    this.policyNumber,
    this.startDate,
    this.endDate,
  });

  final String documentType;
  final String rawText;
  final String? statusMessage;
  final String? plateNumber;
  final String? vin;
  final int? year;
  final String? brand;
  final String? model;
  final String? insurerName;
  final String? policyNumber;
  final DateTime? startDate;
  final DateTime? endDate;
}

// Runs local latin ml kit ocr and deterministic regex parsing.
class OcrExtractionService {
  static const List<String> _knownBrands = [
    'Dacia',
    'Renault',
    'Peugeot',
    'Volkswagen',
    'Hyundai',
    'Toyota',
    'Citroën',
    'Citroen',
    'Mercedes',
    'BMW',
    'Audi',
    'Ford',
    'Fiat',
    'Kia',
    'Nissan',
    'Skoda',
    'Seat',
    'Opel',
  ];

  static const List<String> _knownInsurers = [
    'Wafa Assurance',
    'Allianz',
    'AtlantaSanad',
    'RMA',
    'AXA',
    'MCMA',
    'Sanlam',
    'MAMDA',
  ];

  // Recognizes latin text on the working image and parses known fields.
  Future<OcrExtractionResult> extractFromFile(
    File workingFile, {
    required String documentType,
  }) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final inputImage = InputImage.fromFile(workingFile);
      final recognized = await recognizer.processImage(inputImage);
      final rawText = recognized.text.trim();

      if (rawText.isEmpty) {
        return OcrExtractionResult(
          documentType: documentType,
          rawText: '',
          statusMessage:
              'Aucun texte latin détecté. Complétez les champs manuellement.',
        );
      }

      return parseRawText(rawText, documentType: documentType);
    } catch (_) {
      return OcrExtractionResult(
        documentType: documentType,
        rawText: '',
        statusMessage:
            'Lecture OCR indisponible sur cette image. Complétez les champs manuellement.',
      );
    } finally {
      await recognizer.close();
    }
  }

  // Parses deterministic fields from raw ocr text without fabricating values.
  static OcrExtractionResult parseRawText(
    String rawText, {
    required String documentType,
  }) {
    if (documentType == 'carte_grise') {
      return _parseCarteGrise(rawText);
    }
    return _parseAttestation(rawText);
  }

  // Extracts plate number, vin, year, brand, and model from carte grise text.
  static OcrExtractionResult _parseCarteGrise(String rawText) {
    final plateMatch = RegExp(
      r'\b(\d{1,5}[-\s]?[A-Z]{1,3}[-\s]?\d{1,2})\b',
      caseSensitive: false,
    ).firstMatch(rawText);

    final vinMatch = RegExp(r'\b([A-HJ-NPR-Z0-9]{17})\b').firstMatch(rawText);

    int? year;
    for (final match in RegExp(r'\b(19[89]\d|20[0-2]\d)\b').allMatches(rawText)) {
      final parsed = int.tryParse(match.group(1)!);
      if (parsed != null && parsed >= 1980 && parsed <= 2026) {
        year = parsed;
        break;
      }
    }

    String? brand;
    String? model;
    for (final candidate in _knownBrands) {
      final brandRegex = RegExp(
        '\\b${RegExp.escape(candidate)}\\b(?:\\s+([A-Za-z0-9-]{2,20}))?',
        caseSensitive: false,
      );
      final match = brandRegex.firstMatch(rawText);
      if (match != null) {
        brand = candidate == 'Citroen' ? 'Citroën' : candidate;
        final adjacent = match.group(1)?.trim();
        if (adjacent != null && adjacent.isNotEmpty) {
          model = adjacent;
        }
        break;
      }
    }

    return OcrExtractionResult(
      documentType: 'carte_grise',
      rawText: rawText,
      plateNumber: plateMatch?.group(1)?.toUpperCase(),
      vin: vinMatch?.group(1),
      year: year,
      brand: brand,
      model: model,
    );
  }

  // Extracts insurer name, policy reference, and dates from attestation text.
  static OcrExtractionResult _parseAttestation(String rawText) {
    String? insurerName;
    for (final candidate in _knownInsurers) {
      if (RegExp('\\b${RegExp.escape(candidate)}\\b', caseSensitive: false)
          .hasMatch(rawText)) {
        insurerName = candidate;
        break;
      }
    }

    final policyMatch = RegExp(
      r'(?:police|contrat|n°|ref)\s*[:#-]?\s*([A-Z0-9/-]{5,24})',
      caseSensitive: false,
    ).firstMatch(rawText);

    final dates = _extractDates(rawText);
    final startDate = dates.isNotEmpty ? dates.first : null;
    final endDate = dates.length > 1 ? dates[1] : null;

    return OcrExtractionResult(
      documentType: 'attestation',
      rawText: rawText,
      insurerName: insurerName,
      policyNumber: policyMatch?.group(1)?.toUpperCase(),
      startDate: startDate,
      endDate: endDate,
    );
  }

  // Extracts chronological dates formatted as dd/mm/yyyy, dd-mm-yyyy, or yyyy-mm-dd.
  static List<DateTime> _extractDates(String rawText) {
    final results = <DateTime>[];

    for (final match
        in RegExp(r'\b(\d{2})[/-](\d{2})[/-](\d{4})\b').allMatches(rawText)) {
      final day = int.tryParse(match.group(1)!);
      final month = int.tryParse(match.group(2)!);
      final year = int.tryParse(match.group(3)!);
      if (day != null &&
          month != null &&
          year != null &&
          month >= 1 &&
          month <= 12 &&
          day >= 1 &&
          day <= 31) {
        results.add(DateTime(year, month, day));
      }
    }

    for (final match
        in RegExp(r'\b(\d{4})-(\d{2})-(\d{2})\b').allMatches(rawText)) {
      final year = int.tryParse(match.group(1)!);
      final month = int.tryParse(match.group(2)!);
      final day = int.tryParse(match.group(3)!);
      if (day != null &&
          month != null &&
          year != null &&
          month >= 1 &&
          month <= 12 &&
          day >= 1 &&
          day <= 31) {
        results.add(DateTime(year, month, day));
      }
    }

    results.sort();
    return results;
  }
}
