import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_sliver_scaffold.dart';
import '../../shared/widgets/hero_command_card.dart';
import '../../shared/widgets/state_views.dart';
import '../../shared/widgets/status_pill.dart';
import '../auth/auth_controller.dart';
import '../claims/claims_repository.dart';
import '../notifications/notification_center_screen.dart';
import '../policies/policies_repository.dart';
import '../policies/policy_status_helper.dart';

// Displays the executive policyholder command center with live metrics and alerts.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final spacing = context.appSpacing;
    final radii = context.appRadii;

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

    final activeContractsCount = summaryAsync.maybeWhen(
      data: (s) => '${s.activeCount}',
      orElse: () => '—',
    );
    final activeClaimsCount = claimsAsync.maybeWhen(
      data: (c) => '${c.length}',
      orElse: () => '—',
    );
    final requestedDocsCount = claimsAsync.maybeWhen(
      data: (c) =>
          '${c.where((e) => e.status == 'pieces_complementaires').length}',
      orElse: () => '—',
    );

    return AppSliverScaffold(
      title: 'InsureFlow AI',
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
      slivers: [
        SliverPadding(
          padding: EdgeInsets.all(spacing.lg),
          sliver: SliverList.list(
            children: [
              Container(
                padding: EdgeInsets.all(spacing.md),
                decoration: BoxDecoration(
                  color: colors.warningBg,
                  borderRadius: BorderRadius.circular(radii.md),
                  border: Border.all(
                    color: colors.warning.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, size: 18, color: colors.warning),
                    SizedBox(width: spacing.sm),
                    Expanded(
                      child: Text(
                        'Application de démonstration — données fictives uniquement, sans valeur contractuelle.',
                        style: TextStyle(fontSize: 12, color: colors.warning),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: spacing.md),
              HeroCommandCard(
                title: 'Bonjour, $displayName',
                subtitle: 'Espace assuré • Suivi en temps réel',
                badge: const StatusPill(
                  label: 'Démo active',
                  icon: Icons.verified_user_outlined,
                  tone: StatusTone.info,
                ),
                metrics: [
                  HeroMetric(label: 'Contrats actifs', value: activeContractsCount),
                  HeroMetric(label: 'Sinistres en cours', value: activeClaimsCount),
                  HeroMetric(label: 'Pièces demandées', value: requestedDocsCount),
                ],
              ),
              SizedBox(height: spacing.xl),
              const SectionHeader(title: 'Actions rapides'),
              SizedBox(height: spacing.md),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: spacing.md,
                crossAxisSpacing: spacing.md,
                childAspectRatio: 1.5,
                children: [
                  _BentoTile(
                    icon: Icons.assignment_late_outlined,
                    label: 'Déclarer un sinistre',
                    toneColor: colors.danger,
                    onTap: () => context.push('/sinistres/nouveau'),
                  ),
                  _BentoTile(
                    icon: Icons.document_scanner_outlined,
                    label: 'Scanner un document',
                    toneColor: colors.tealAccent,
                    onTap: () => context.push('/contrats/nouveau'),
                  ),
                  _BentoTile(
                    icon: Icons.add_circle_outline,
                    label: 'Ajouter un contrat',
                    toneColor: colors.primaryAccent,
                    onTap: () => context.push('/contrats/nouveau'),
                  ),
                  _BentoTile(
                    icon: Icons.support_agent_outlined,
                    label: 'Assistance 24/7',
                    toneColor: colors.info,
                    onTap: () => context.go('/assistance'),
                  ),
                ],
              ),
              SizedBox(height: spacing.xl),
              summaryAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (_, __) => ErrorRetryCard(
                  message: 'Impossible de charger les alertes contrats.',
                  onRetry: () => ref.invalidate(homePolicyAlertsProvider),
                ),
                data: (summary) {
                  if (summary.expiringOrExpired.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionHeader(title: 'Contrats proches de l’échéance'),
                      SizedBox(height: spacing.sm),
                      ...summary.expiringOrExpired.map((policy) {
                        final info = evaluatePolicyExpiry(
                          startDate: policy.startDate,
                          endDate: policy.endDate,
                        );
                        return Card(
                          child: ListTile(
                            title: Text(policy.insurerName),
                            subtitle: Text(policy.policyNumber),
                            trailing: StatusPill(
                              label: info.badgeLabel,
                              icon: Icons.schedule,
                              tone: info.state == PolicyExpiryState.expired
                                  ? StatusTone.danger
                                  : StatusTone.warning,
                            ),
                            onTap: () => context.push('/contrats/${policy.id}'),
                          ),
                        );
                      }),
                      SizedBox(height: spacing.lg),
                    ],
                  );
                },
              ),
              SectionHeader(
                title: 'Activité récente',
                trailing: TextButton(
                  onPressed: () => context.go('/sinistres'),
                  child: const Text('Tout voir'),
                ),
              ),
              SizedBox(height: spacing.sm),
              claimsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => ErrorRetryCard(
                  message: 'Impossible de charger vos sinistres.',
                  onRetry: () => ref.invalidate(homeClaimsSummaryProvider),
                ),
                data: (claims) {
                  if (claims.isEmpty) {
                    return const EmptyStateView(
                      icon: Icons.assignment_outlined,
                      message: 'Aucun sinistre actif.',
                    );
                  }
                  return Column(
                    children: claims.take(3).map((claim) {
                      return Card(
                        child: ListTile(
                          title: Text(claim.reference),
                          subtitle: Text(claim.locationLabel),
                          trailing: StatusPill(
                            label: claim.statusLabel,
                            icon: Icons.circle,
                            tone: StatusTone.info,
                          ),
                          onTap: () => context.push('/sinistres/${claim.id}'),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// Renders a compact bento quick-action tile with tinted icon badge.
class _BentoTile extends StatelessWidget {
  const _BentoTile({
    required this.icon,
    required this.label,
    required this.toneColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color toneColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final spacing = context.appSpacing;
    final radii = context.appRadii;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(radii.md),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: EdgeInsets.all(spacing.sm),
                decoration: BoxDecoration(
                  color: toneColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(radii.sm),
                ),
                child: Icon(icon, color: toneColor, size: 20),
              ),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
