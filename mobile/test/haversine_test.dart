import 'package:flutter_test/flutter_test.dart';
import 'package:insureflow_mobile/features/assistance/haversine.dart';
import 'package:latlong2/latlong.dart';

// Verifies spherical haversine distance calculation between moroccan cities.
void main() {
  test('Calculates zero distance for identical coordinates', () {
    const casablanca = LatLng(33.5731, -7.5898);
    expect(calculateHaversineKm(casablanca, casablanca), closeTo(0.0, 0.001));
  });

  test('Calculates approximate straight-line distance between Casablanca and Rabat', () {
    const casablanca = LatLng(33.5731, -7.5898);
    const rabat = LatLng(34.0209, -6.8416);
    final km = calculateHaversineKm(casablanca, rabat);
    expect(km, greaterThan(80.0));
    expect(km, lessThan(95.0));
  });
}
