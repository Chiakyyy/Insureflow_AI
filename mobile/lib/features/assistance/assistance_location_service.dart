import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

// Provides city presets and foreground gps resolution for assistance.
class AssistanceLocationService {
  static const Map<String, LatLng> cityPresets = {
    'Casablanca': LatLng(33.5731, -7.5898),
    'Rabat': LatLng(34.0209, -6.8416),
    'Marrakech': LatLng(31.6295, -7.9811),
    'Tanger': LatLng(35.7595, -5.8340),
    'Fès': LatLng(34.0181, -5.0078),
    'Agadir': LatLng(30.4278, -9.5981),
    'Beni Mellal': LatLng(32.3373, -6.3498),
  };

  // Attempts foreground gps lookup and returns coordinates or a french notice.
  static Future<({LatLng? coordinates, String? notice, bool openSettings})>
      getForegroundLocation() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        return (
          coordinates: null,
          notice:
              'Localisation GPS désactivée. Utilisation du point de référence manuel.',
          openSettings: true,
        );
      }

      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return (
          coordinates: null,
          notice:
              'Permission GPS refusée. Sélectionnez une ville ou touchez la carte.',
          openSettings: perm == LocationPermission.deniedForever,
        );
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 10),
        ),
      );
      return (
        coordinates: LatLng(pos.latitude, pos.longitude),
        notice: null,
        openSettings: false,
      );
    } catch (_) {
      return (
        coordinates: null,
        notice:
            'Position GPS indisponible. Point de référence manuel utilisé.',
        openSettings: false,
      );
    }
  }
}
