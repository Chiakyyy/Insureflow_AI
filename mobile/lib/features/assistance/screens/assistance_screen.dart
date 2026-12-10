import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../assistance_location_service.dart';
import '../assistance_models.dart';
import '../assistance_repository.dart';
import '../haversine.dart';

// Displays interactive openstreetmap partners, gps fallback, and directions.
class AssistanceScreen extends ConsumerStatefulWidget {
  const AssistanceScreen({super.key});

  @override
  ConsumerState<AssistanceScreen> createState() => _AssistanceScreenState();
}

class _AssistanceScreenState extends ConsumerState<AssistanceScreen> {
  final MapController _mapController = MapController();

  LatLng _referencePoint = AssistanceLocationService.cityPresets['Casablanca']!;
  String _selectedCity = 'Casablanca';
  String? _selectedType;
  String? _locationNotice;
  bool _showOpenSettings = false;
  bool _isLoading = true;
  bool _fromStaleCache = false;
  String? _errorMessage;
  List<AssistancePartner> _partners = [];

  @override
  void initState() {
    super.initState();
    _initLocationAndPartners();
  }

  // Loads partners and attempts foreground gps lookup on screen entry.
  Future<void> _initLocationAndPartners() async {
    await Future.wait([
      _loadPartners(),
      _useDeviceGps(),
    ]);
  }

  // Fetches active assistance partners from supabase or offline cache.
  Future<void> _loadPartners({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await ref
          .read(assistanceRepositoryProvider)
          .fetchActivePartners(forceRefresh: forceRefresh);
      if (mounted) {
        setState(() {
          _partners = result.partners;
          _fromStaleCache = result.fromStaleCache;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Impossible de charger le référentiel d’assistance.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Requests foreground gps coordinates and centers the map when available.
  Future<void> _useDeviceGps() async {
    final result = await AssistanceLocationService.getForegroundLocation();
    if (!mounted) {
      return;
    }

    setState(() {
      _locationNotice = result.notice;
      _showOpenSettings = result.openSettings;
      if (result.coordinates != null) {
        _referencePoint = result.coordinates!;
        _mapController.move(_referencePoint, 12);
      }
    });
  }

  // Returns filtered partners sorted nearest-first by haversine distance.
  List<({AssistancePartner partner, double distanceKm})> _sortedPartners() {
    final filtered = _selectedType == null
        ? _partners
        : _partners.where((p) => p.partnerType == _selectedType).toList();

    final withDistance = filtered
        .map(
          (p) => (
            partner: p,
            distanceKm: calculateHaversineKm(_referencePoint, p.coordinates),
          ),
        )
        .toList();

    withDistance.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return withDistance;
  }

  // Opens external turn-by-turn directions in the device maps app.
  Future<void> _openDirections(AssistancePartner partner) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${partner.latitude},${partner.longitude}',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  // Displays the partner detail sheet with routing and demo call notice.
  void _showPartnerSheet(AssistancePartner partner, double distanceKm) {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  partner.name,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  '${partner.typeLabel} • ${partner.city} • '
                  '${distanceKm.toStringAsFixed(1)} km à vol d’oiseau',
                ),
                const SizedBox(height: 6),
                Text(partner.address),
                if (partner.openingHours != null) ...[
                  const SizedBox(height: 4),
                  Text('Horaires : ${partner.openingHours}'),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => _openDirections(partner),
                  icon: const Icon(Icons.directions_outlined),
                  label: const Text('Ouvrir l’itinéraire (Maps)'),
                ),
                const SizedBox(height: 10),
                if (partner.isPhoneVerified && partner.phone != null)
                  OutlinedButton.icon(
                    onPressed: () => launchUrl(
                      Uri.parse('tel:${partner.phone}'),
                    ),
                    icon: const Icon(Icons.call_outlined),
                    label: const Text('Appeler'),
                  )
                else
                  const Text(
                    'Appel et réservation désactivés (partenaire fictif de démonstration)',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                    textAlign: TextAlign.center,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sorted = _sortedPartners();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Assistance'),
        actions: [
          IconButton(
            tooltip: 'Ma position GPS',
            onPressed: _useDeviceGps,
            icon: const Icon(Icons.my_location),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.amber.shade50,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: const Text(
              'Référentiel fictif de démonstration — aucune intervention réelle n’est déclenchée.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          if (_fromStaleCache)
            Container(
              width: double.infinity,
              color: Colors.orange.shade50,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: const Text(
                'Réseau indisponible — affichage du dernier référentiel chargé, carte hors ligne non garantie.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          if (_locationNotice != null)
            Container(
              width: double.infinity,
              color: Colors.blue.shade50,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _locationNotice!,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  if (_showOpenSettings)
                    TextButton(
                      onPressed: Geolocator.openLocationSettings,
                      child: const Text('Paramètres'),
                    ),
                ],
              ),
            ),
          SizedBox(
            height: 230,
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _referencePoint,
                initialZoom: 11,
                onTap: (_, point) {
                  setState(() {
                    _referencePoint = point;
                  });
                },
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.insureflow.ai.mobile',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _referencePoint,
                      width: 36,
                      height: 36,
                      child: const Icon(
                        Icons.person_pin_circle,
                        color: Colors.blue,
                        size: 36,
                      ),
                    ),
                    ...sorted.map(
                      (entry) => Marker(
                        point: entry.partner.coordinates,
                        width: 34,
                        height: 34,
                        child: GestureDetector(
                          onTap: () => _showPartnerSheet(
                            entry.partner,
                            entry.distanceKm,
                          ),
                          child: const Icon(
                            Icons.location_on,
                            color: Colors.red,
                            size: 32,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution('OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _selectedCity,
                    decoration: const InputDecoration(
                      labelText: 'Ville de référence',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: AssistanceLocationService.cityPresets.keys
                        .map(
                          (city) => DropdownMenuItem(
                            value: city,
                            child: Text(city),
                          ),
                        )
                        .toList(),
                    onChanged: (city) {
                      if (city != null) {
                        setState(() {
                          _selectedCity = city;
                          _referencePoint =
                              AssistanceLocationService.cityPresets[city]!;
                          _mapController.move(_referencePoint, 12);
                        });
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Tous'),
                  selected: _selectedType == null,
                  onSelected: (_) => setState(() => _selectedType = null),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Garages'),
                  selected: _selectedType == 'garage',
                  onSelected: (_) => setState(() => _selectedType = 'garage'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Agences'),
                  selected: _selectedType == 'agence',
                  onSelected: (_) => setState(() => _selectedType = 'agence'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Dépannage'),
                  selected: _selectedType == 'depannage',
                  onSelected: (_) =>
                      setState(() => _selectedType = 'depannage'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: OutlinedButton(
                          onPressed: () => _loadPartners(forceRefresh: true),
                          child: const Text('Réessayer'),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => _loadPartners(forceRefresh: true),
                        child: ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: sorted.length,
                          itemBuilder: (context, index) {
                            final item = sorted[index];
                            return Card(
                              child: ListTile(
                                title: Text(item.partner.name),
                                subtitle: Text(
                                  '${item.partner.typeLabel} • ${item.partner.city} • '
                                  '${item.distanceKm.toStringAsFixed(1)} km à vol d’oiseau',
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => _showPartnerSheet(
                                  item.partner,
                                  item.distanceKm,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
