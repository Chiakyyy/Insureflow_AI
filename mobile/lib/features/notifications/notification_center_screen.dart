import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../claims/offline/offline_drafts_db.dart';

// Represents an in-app notification item derived from claim updates.
class InAppNotificationItem {
  const InAppNotificationItem({
    required this.id,
    required this.claimId,
    required this.title,
    required this.subtitle,
    required this.createdAt,
    required this.isRead,
  });

  final String id;
  final String claimId;
  final String title;
  final String subtitle;
  final DateTime createdAt;
  final bool isRead;
}

// Loads in-app notifications from claim status history and document requests.
final inAppNotificationsProvider =
    FutureProvider<List<InAppNotificationItem>>((ref) async {
  final client = Supabase.instance.client;
  final user = client.auth.currentUser;
  if (user == null) {
    return const [];
  }

  final readIds =
      await ref.read(offlineDraftsDbProvider).fetchReadNotificationIds(user.id);

  final historyRows = await client
      .from('claim_status_history')
      .select('id, claim_id, to_status, reason, created_at')
      .order('created_at', ascending: false)
      .limit(20);

  final requestRows = await client
      .from('claim_document_requests')
      .select('id, claim_id, document_type, comment, status, created_at')
      .order('created_at', ascending: false)
      .limit(20);

  final items = <InAppNotificationItem>[
    for (final row in historyRows)
      InAppNotificationItem(
        id: 'hist_${row['id']}',
        claimId: row['claim_id'] as String,
        title: 'Statut mis à jour : ${row['to_status']}',
        subtitle: (row['reason'] as String?) ?? 'Mise à jour du dossier.',
        createdAt: DateTime.parse(row['created_at'] as String),
        isRead: readIds.contains('hist_${row['id']}'),
      ),
    for (final row in requestRows)
      InAppNotificationItem(
        id: 'req_${row['id']}',
        claimId: row['claim_id'] as String,
        title: 'Pièce demandée : ${row['document_type']}',
        subtitle: row['comment'] as String,
        createdAt: DateTime.parse(row['created_at'] as String),
        isRead: readIds.contains('req_${row['id']}'),
      ),
  ];

  items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return items;
});

// Displays the policyholder in-app notification center.
class NotificationCenterScreen extends ConsumerStatefulWidget {
  const NotificationCenterScreen({super.key});

  @override
  ConsumerState<NotificationCenterScreen> createState() =>
      _NotificationCenterScreenState();
}

class _NotificationCenterScreenState
    extends ConsumerState<NotificationCenterScreen> {
  bool _isNavigating = false;

  // Marks the tapped notification read and switches to the claim detail tab.
  Future<void> _onNotificationTap(InAppNotificationItem item) async {
    if (_isNavigating) {
      return;
    }
    _isNavigating = true;

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null && !item.isRead) {
        await ref
            .read(offlineDraftsDbProvider)
            .markNotificationsRead(user.id, [item.id]);
        ref.invalidate(inAppNotificationsProvider);
      }
      if (!mounted) {
        return;
      }
      context.go('/sinistres/${item.claimId}');
    } finally {
      _isNavigating = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final notificationsAsync = ref.watch(inAppNotificationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Centre de notifications'),
        actions: [
          notificationsAsync.maybeWhen(
            data: (items) => TextButton(
              onPressed: items.any((i) => !i.isRead)
                  ? () async {
                      final user = Supabase.instance.client.auth.currentUser;
                      if (user == null) {
                        return;
                      }
                      await ref
                          .read(offlineDraftsDbProvider)
                          .markNotificationsRead(
                            user.id,
                            items.map((e) => e.id).toList(),
                          );
                      ref.invalidate(inAppNotificationsProvider);
                    }
                  : null,
              child: const Text('Tout marquer comme lu'),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: notificationsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(
          child: OutlinedButton(
            onPressed: () => ref.invalidate(inAppNotificationsProvider),
            child: const Text('Réessayer'),
          ),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const Center(
              child: Text('Aucune notification pour le moment.'),
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(inAppNotificationsProvider);
              await ref.read(inAppNotificationsProvider.future);
            },
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return Card(
                color: item.isRead ? null : Colors.blue.shade50,
                child: ListTile(
                  leading: Icon(
                    item.isRead
                        ? Icons.notifications_none
                        : Icons.notifications_active,
                  ),
                  title: Text(item.title),
                  subtitle: Text(item.subtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _onNotificationTap(item),
                ),
              );
            },
            ),
          );
        },
      ),
    );
  }
}
