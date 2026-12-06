import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

// Entry point of the mobile application.
void main() {
  runApp(const InsureFlowApp());
}

// Root widget configuring the material theme and home screen.
class InsureFlowApp extends StatelessWidget {
  const InsureFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'InsureFlow AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F4C81)),
        useMaterial3: true,
      ),
      home: const SmokeTestHomePage(),
    );
  }
}

// Home screen displaying the demo banner and hardware smoke-test cards.
class SmokeTestHomePage extends StatefulWidget {
  const SmokeTestHomePage({super.key});

  @override
  State<SmokeTestHomePage> createState() => _SmokeTestHomePageState();
}

class _SmokeTestHomePageState extends State<SmokeTestHomePage> {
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
      appBar: AppBar(
        title: const Text('InsureFlow AI'),
        centerTitle: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber.shade300),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: Colors.amber),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Application de démonstration — données fictives uniquement, sans valeur contractuelle',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SmokeTestCard(
            title: 'Tester la caméra',
            subtitle: _cameraStatus,
            icon: Icons.camera_alt_outlined,
            isLoading: _isTestingCamera,
            onPressed: _testCamera,
          ),
          const SizedBox(height: 12),
          _SmokeTestCard(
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
class _SmokeTestCard extends StatelessWidget {
  const _SmokeTestCard({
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
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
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
