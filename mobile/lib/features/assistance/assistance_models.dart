import 'package:latlong2/latlong.dart';

// Represents an assistance partner from the directory.
class AssistancePartner {
  const AssistancePartner({
    required this.id,
    required this.name,
    required this.partnerType,
    required this.city,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.phone,
    required this.isPhoneVerified,
    this.openingHours,
    required this.isDemo,
  });

  final String id;
  final String name;
  final String partnerType;
  final String city;
  final String address;
  final double latitude;
  final double longitude;
  final String? phone;
  final bool isPhoneVerified;
  final String? openingHours;
  final bool isDemo;

  // Builds a partner model from a supabase json map.
  factory AssistancePartner.fromJson(Map<String, dynamic> json) {
    return AssistancePartner(
      id: json['id'] as String,
      name: json['name'] as String,
      partnerType: json['partner_type'] as String,
      city: json['city'] as String,
      address: json['address'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      phone: json['phone'] as String?,
      isPhoneVerified: (json['is_phone_verified'] as bool?) ?? false,
      openingHours: json['opening_hours'] as String?,
      isDemo: (json['is_demo'] as bool?) ?? true,
    );
  }

  // Returns the map coordinates for this partner.
  LatLng get coordinates => LatLng(latitude, longitude);

  // Returns a french label for the partner type.
  String get typeLabel {
    switch (partnerType) {
      case 'garage':
        return 'Garage';
      case 'agence':
        return 'Agence';
      case 'depannage':
        return 'Dépannage';
      default:
        return partnerType;
    }
  }
}
