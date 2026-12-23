import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:insureflow_mobile/features/policies/policy_document_service.dart';
import 'package:insureflow_mobile/features/policies/policy_status_helper.dart';

// Verifies date-driven expiry states and magic-byte mime detection.
void main() {
  test('Evaluates expired, expiring soon, and active policy dates', () {
    final today = DateTime(2026, 6, 1);

    final expired = evaluatePolicyExpiry(
      startDate: DateTime(2025, 1, 1),
      endDate: DateTime(2026, 5, 31),
      referenceDate: today,
    );
    expect(expired.state, PolicyExpiryState.expired);

    final soon = evaluatePolicyExpiry(
      startDate: DateTime(2025, 6, 15),
      endDate: DateTime(2026, 6, 20),
      referenceDate: today,
    );
    expect(soon.state, PolicyExpiryState.expiringSoon);
    expect(soon.daysRemaining, 19);

    final active = evaluatePolicyExpiry(
      startDate: DateTime(2026, 1, 1),
      endDate: DateTime(2026, 12, 31),
      referenceDate: today,
    );
    expect(active.state, PolicyExpiryState.active);
  });

  test('Detects valid pdf and image magic bytes and rejects unknown bytes', () {
    expect(
      PolicyDocumentService.detectMimeType(
        Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2D, 0x31]),
      ),
      'application/pdf',
    );
    expect(
      PolicyDocumentService.detectMimeType(
        Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]),
      ),
      'image/jpeg',
    );
    expect(
      PolicyDocumentService.detectMimeType(
        Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D]),
      ),
      'image/png',
    );
    expect(
      PolicyDocumentService.detectMimeType(
        Uint8List.fromList([0x4D, 0x5A, 0x90, 0x00]),
      ),
      isNull,
    );
  });

  test('Excludes expired policies from active tab and keeps today/future', () {
    final today = DateTime(2026, 6, 15);
    expect(
      isPolicyActiveForTab(
        isArchived: false,
        endDate: DateTime(2026, 6, 14),
        referenceDate: today,
      ),
      isFalse,
    );
    expect(
      isPolicyActiveForTab(
        isArchived: false,
        endDate: DateTime(2026, 6, 15),
        referenceDate: today,
      ),
      isTrue,
    );
    expect(
      isPolicyActiveForTab(
        isArchived: true,
        endDate: DateTime(2026, 12, 31),
        referenceDate: today,
      ),
      isFalse,
    );
  });
}
