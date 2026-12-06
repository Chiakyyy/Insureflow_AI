import 'package:flutter/material.dart';

// Placeholder screen for upcoming claim wizard and tracking.
class ClaimsScreen extends StatelessWidget {
  const ClaimsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sinistres')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Module Déclaration et suivi des sinistres — disponible en Phase P4.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
