import 'package:flutter/material.dart';

// Placeholder screen for upcoming vehicle and policy management.
class ContractsScreen extends StatelessWidget {
  const ContractsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Contrats')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Module Contrats et Véhicules — disponible en Phase P2.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
