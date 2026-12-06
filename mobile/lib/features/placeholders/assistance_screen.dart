import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

// Displays the assistance tab with camera and location hardware checks.
class AssistanceScreen extends StatefulWidget {
  const AssistanceScreen({super.key});

  @override
  State<AssistanceScreen> createState() => _AssistanceScreenState();
}

class _AssistanceScreenState extends State<AssistanceScreen> {
  final ImagePicker _picker = ImagePicker();
  String _cameraStatus = 'Aucun test effectué.';
  String _gpsStatus = 'Aucun test effectué.';
  bool _isTestingCamera = false;
  bool _isTestingGps = false;

  // Captures a photo with the device camera and reads its dimensions in memory.
  Future<void> _testCamera() async {
    setState(() {
      _isTestingCamera = true;
      _cameraStatus = 'Ouverture de la caméra...';
    });

    try {
      final XFile? photo = await _picker.pickImage(source: ImageSource.camera);
      if (photo == null) {
        setState(() {
          _cameraStatus = 'Capture annulée par l’utilisateur.';
        });
        return;
      }

      final bytes = await photo.readAsBytes();
      final decoded = await decodeImageFromList(bytes);
      setState(() {
        _cameraStatus =
            'Photo capturée : ${decoded.width} × ${decoded.height} px';
      });
    } catch (error) {
      setState(() {
        _cameraStatus = 'Erreur ou permission caméra refusée : $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isTestingCamera = false;
        });
      }
    }
  }

  // Requests foreground location permission and reads the current coordinates.
  Future<void> _testGps() async {
    setState(() {
      _isTestingGps = true;
      _gpsStatus = 'Vérification des services de localisation...';
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _gpsStatus = 'Le service de localisation est désactivé.';
        });
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        setState(() {
          _gpsStatus = 'Permission de localisation refusée.';
        });
        return;
      }

      final position = await Geolocator.getCurrentPosition();
      setState(() {
        _gpsStatus =
            'Position : ${position.latitude.toStringAsFixed(5)}, '
            '${position.longitude.toStringAsFixed(5)}';
      });
    } catch (error) {
      setState(() {
        _gpsStatus = 'Erreur lors de la lecture GPS : $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isTestingGps = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Assistance')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _HardwareCheckCard(
            title: 'Tester la caméra',
            subtitle: _cameraStatus,
            icon: Icons.camera_alt_outlined,
            isLoading: _isTestingCamera,
            onPressed: _testCamera,
          ),
          const SizedBox(height: 12),
          _HardwareCheckCard(
            title: 'Tester la position GPS',
            subtitle: _gpsStatus,
            icon: Icons.location_on_outlined,
            isLoading: _isTestingGps,
            onPressed: _testGps,
          ),
        ],
      ),
    );
  }
}

// Reusable card widget for running a single hardware smoke test.
class _HardwareCheckCard extends StatelessWidget {
  const _HardwareCheckCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isLoading,
    required this.onPressed,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool isLoading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: isLoading ? null : onPressed,
              child: Text(isLoading ? 'Test en cours...' : title),
            ),
          ],
        ),
      ),
    );
  }
}
