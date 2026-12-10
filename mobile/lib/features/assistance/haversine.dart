import 'dart:math' as math;
import 'package:latlong2/latlong.dart';

// Calculates straight-line spherical distance in kilometers between two points.
double calculateHaversineKm(LatLng from, LatLng to) {
  const earthRadiusKm = 6371.0;
  final dLat = _toRadians(to.latitude - from.latitude);
  final dLon = _toRadians(to.longitude - from.longitude);

  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_toRadians(from.latitude)) *
          math.cos(_toRadians(to.latitude)) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);

  final c = 2 * math.asin(math.min(1.0, math.sqrt(a)));
  return earthRadiusKm * c;
}

// Converts degrees to radians for trigonometric calculations.
double _toRadians(double degrees) => degrees * (math.pi / 180.0);
