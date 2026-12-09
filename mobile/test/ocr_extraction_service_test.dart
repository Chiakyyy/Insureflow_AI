import 'package:flutter_test/flutter_test.dart';
import 'package:insureflow_mobile/features/scanner/services/ocr_extraction_service.dart';

// Verifies deterministic regex extraction for carte grise and attestation text.
void main() {
  test('Extracts carte grise plate, vin, year, brand, and model', () {
    const sample = '''
    ROYAUME DU MAROC
    Immatriculation: 12345-A-1
    Marque: Dacia Sandero
    Annee: 2022
    VIN: VF1BB123456789012
    ''';

    final result = OcrExtractionService.parseRawText(
      sample,
      documentType: 'carte_grise',
    );

    expect(result.plateNumber, '12345-A-1');
    expect(result.brand, 'Dacia');
    expect(result.model, 'Sandero');
    expect(result.year, 2022);
    expect(result.vin, 'VF1BB123456789012');
  });

  test('Extracts attestation insurer, policy number, and chronological dates', () {
    const sample = '''
    Wafa Assurance
    Police: POL-2026-8891
    Du 01/01/2026 au 31/12/2026
    ''';

    final result = OcrExtractionService.parseRawText(
      sample,
      documentType: 'attestation',
    );

    expect(result.insurerName, 'Wafa Assurance');
    expect(result.policyNumber, 'POL-2026-8891');
    expect(result.startDate, DateTime(2026, 1, 1));
    expect(result.endDate, DateTime(2026, 12, 31));
  });
}
