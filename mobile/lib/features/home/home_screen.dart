import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../auth/auth_controller.dart';
import '../claims/claims_repository.dart';
import '../notifications/notification_center_screen.dart';
import '../policies/policies_repository.dart';
import '../policies/policy_status_helper.dart';

// Displays the policyholder dashboard with live contract expiry alerts.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final summaryAsync = ref.watch(homePolicyAlertsProvider);
    final claimsAsync = ref.watch(homeClaimsSummaryProvider);
    final notificationsAsync = ref.watch(inAppNotificationsProvider);
    final unreadCount = notificationsAsync.maybeWhen(
      data: (items) => items.where((i) => !i.isRead).length,
      orElse: () => 0,
    );
    final displayName =
        authState.profile?.displayName ?? authState.session?.user.email ?? 'Assuré';

    return Scaffold(
      appBar: AppBar(
        title: const Text('InsureFlow AI'),
        actions: [
          IconButton(
            tooltip: 'Centre de notifications',
            onPressed: () => context.push('/notifications'),
            icon: Badge(
              isLabelVisible: unreadCount > 0,
              label: Text('$unreadCount'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(homePolicyAlertsProvider);
          ref.invalidate(homeClaimsSummaryProvider);
          ref.invalidate(inAppNotificationsProvider);
          await Future.wait([
            ref.read(homePolicyAlertsProvider.future),
            ref.read(homeClaimsSummaryProvider.future),
            ref.read(inAppNotificationsProvider.future),
          ]);
        },
        child: ListView(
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
          summaryAsync.when(
            loading: () => const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
            error: (_, __) => Card(
              child: ListTile(
                title: const Text('Impossible de charger les alertes contrats.'),
                trailing: TextButton(
                  onPressed: () => ref.invalidate(homePolicyAlertsProvider),
                  child: const Text('Réessayer'),
                ),
              ),
            ),
            data: (summary) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.directions_car_outlined),
                      title: Text('Contrats actifs : ${summary.activeCount}'),
                      subtitle: const Text('Accéder à vos véhicules et polices'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.go('/contrats'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (summary.expiringOrExpired.isNotEmpty) ...[
                    Text(
                      'Contrats proches de l’échéance',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    ...summary.expiringOrExpired.map((policy) {
                      final info = evaluatePolicyExpiry(
                        startDate: policy.startDate,
                        endDate: policy.endDate,
                      );
                      return Card(
                        color: info.state == PolicyExpiryState.expired
                            ? Colors.red.shade50
                            : Colors.amber.shade50,
                        child: ListTile(
                          title: Text(policy.insurerName),
                          subtitle: Text(
                            '${policy.policyNumber} • ${info.badgeLabel}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push('/contrats/${policy.id}'),
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
          FilledButton.icon(
            onPressed: () => context.push('/contrats/nouveau'),
            icon: const Icon(Icons.add),
            label: const Text('Ajouter un contrat'),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => context.push('/sinistres/nouveau'),
            icon: const Icon(Icons.assignment_late_outlined),
            label: const Text('Déclarer un sinistre'),
          ),
          const SizedBox(height: 8),
          claimsAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (claims) {
              if (claims.isEmpty) {
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.assignment_outlined),
                    title: const Text('Mes sinistres'),
                    subtitle: const Text('Aucun sinistre actif'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/sinistres'),
                  ),
                );
              }
              final latest = claims.first;
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.assignment_outlined),
                  title: Text('Sinistres actifs : ${claims.length}'),
                  subtitle: Text('${latest.reference} • ${latest.statusLabel}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/sinistres/${latest.id}'),
                ),
              );
            },
          ),
        ],
        ),
      ),
    );
  }
}
