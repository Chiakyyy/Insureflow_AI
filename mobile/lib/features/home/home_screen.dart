import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../auth/auth_controller.dart';

// Displays the policyholder dashboard with quick links to core modules.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final displayName =
        authState.profile?.displayName ?? authState.session?.user.email ?? 'Assuré';

    return Scaffold(
      appBar: AppBar(title: const Text('InsureFlow AI')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Bonjour, $displayName',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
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
                    'Application de démonstration — données fictives uniquement, sans valeur contractuelle.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.directions_car_outlined),
              title: const Text('Mes contrats'),
              subtitle: const Text('Gérer vos véhicules et polices (Phase P2)'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/contrats'),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.assignment_outlined),
              title: const Text('Mes sinistres'),
              subtitle: const Text('Déclarer et suivre un sinistre (Phase P4)'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/sinistres'),
            ),
          ),
        ],
      ),
    );
  }
}
