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

  test('Extracts all dataset policy numbers across single and multi-line layouts', () {
    final samples = <String, String>{
      'Police: POL-2026-88412': 'POL-2026-88412',
      'N° de police\nALZ-99301-MA': 'ALZ-99301-MA',
      'Réf. police : ATL-2026-4410': 'ATL-2026-4410',
      'Contrat n°\nSLM-77219': 'SLM-77219',
      'Numéro de police: POL-2026-55109': 'POL-2026-55109',
    };

    for (final entry in samples.entries) {
      final result = OcrExtractionService.parseRawText(
        entry.key,
        documentType: 'attestation',
      );
      expect(result.policyNumber, entry.value);
    }
  });

  test('Rejects plain words, dates, and plates as policy numbers', () {
    const falseSample = '''
    Police d'assurance
    Assurance
    N° de contrat
    01/03/2026
    ''';

    final result = OcrExtractionService.parseRawText(
      falseSample,
      documentType: 'attestation',
    );
    expect(result.policyNumber, isNull);
  });

  test('Extracts standalone policy codes when two-column text is flattened', () {
    const twoColumnSample = '''
    Compagnie
    Police
    Date de début
    Date de fin
    AtlantaSanad (Démo)
    ATL-2026-4410
    2026-01-10
    2027-01-09
    ''';

    final result = OcrExtractionService.parseRawText(
      twoColumnSample,
      documentType: 'attestation',
    );
    expect(result.insurerName, 'AtlantaSanad');
    expect(result.policyNumber, 'ATL-2026-4410');
  });
}
