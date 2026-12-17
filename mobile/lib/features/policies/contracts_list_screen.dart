import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_sliver_scaffold.dart';
import '../../shared/widgets/state_views.dart';
import '../../shared/widgets/status_pill.dart';
import 'policies_repository.dart';
import 'policy_models.dart';
import 'policy_status_helper.dart';
import '../claims/offline/offline_drafts_db.dart';

// Displays the paginated list of active or archived insurance contracts.
class ContractsListScreen extends ConsumerStatefulWidget {
  const ContractsListScreen({super.key});

  @override
  ConsumerState<ContractsListScreen> createState() =>
      _ContractsListScreenState();
}

class _ContractsListScreenState extends ConsumerState<ContractsListScreen> {
  static const int _pageSize = 20;

  bool _showArchived = false;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  bool _usingOfflineCache = false;
  int _currentPage = 0;
  String? _errorMessage;
  List<PolicyModel> _policies = [];

  @override
  void initState() {
    super.initState();
    _loadFirstPage();
  }

  // Loads the initial page of contracts for the selected filter.
  Future<void> _loadFirstPage() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _currentPage = 0;
      _hasMore = true;
    });

    try {
      final repo = ref.read(policiesRepositoryProvider);
      if (!_showArchived) {
        final result = await repo.fetchActivePoliciesWithOfflineFallback();
        ref.invalidate(sqliteDiagnosticsProvider);
        if (mounted) {
          setState(() {
            _policies = result.policies;
            _usingOfflineCache = result.fromOfflineCache;
            _hasMore = !result.fromOfflineCache &&
                result.policies.length == _pageSize;
          });
        }
      } else {
        final items = await repo.fetchPoliciesPage(
          archived: true,
          page: 0,
          pageSize: _pageSize,
        );
        if (mounted) {
          setState(() {
            _policies = items;
            _usingOfflineCache = false;
            _hasMore = items.length == _pageSize;
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Impossible de charger vos contrats.';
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

  // Appends the next page of contracts when available.
  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) {
      return;
    }

    setState(() {
      _isLoadingMore = true;
    });

    try {
      final nextPage = _currentPage + 1;
      final items = await ref
          .read(policiesRepositoryProvider)
          .fetchPoliciesPage(
            archived: _showArchived,
            page: nextPage,
            pageSize: _pageSize,
          );
      if (mounted) {
        setState(() {
          _currentPage = nextPage;
          _policies = [..._policies, ...items];
          _hasMore = items.length == _pageSize;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Erreur lors du chargement des contrats suivants.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingMore = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final spacing = context.appSpacing;

    return AppSliverScaffold(
      title: 'Contrats',
      onRefresh: _loadFirstPage,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/contrats/nouveau');
          if (mounted) {
            _loadFirstPage();
          }
        },
        icon: const Icon(Icons.add),
        label: const Text('Ajouter un contrat'),
      ),
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            spacing.lg,
            spacing.md,
            spacing.lg,
            spacing.sm,
          ),
          sliver: SliverList.list(
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('En cours / Actifs'),
                  ),
                  ButtonSegment(value: true, label: Text('Archivés')),
                ],
                selected: {_showArchived},
                onSelectionChanged: (selection) {
                  setState(() {
                    _showArchived = selection.first;
                  });
                  _loadFirstPage();
                },
              ),
              SizedBox(height: spacing.sm),
              Text(
                'Les contrats et garanties saisis manuellement ne sont pas vérifiés par un assureur.',
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              ),
              if (_usingOfflineCache) ...[
                SizedBox(height: spacing.sm),
                const StatusPill(
                  label: 'Mode hors ligne : cache local',
                  icon: Icons.cloud_off_outlined,
                  tone: StatusTone.warning,
                ),
              ],
            ],
          ),
        ),
        _buildSliverBody(),
      ],
    );
  }

  // Renders loading, error, empty, or paginated sliver list states.
  Widget _buildSliverBody() {
    final spacing = context.appSpacing;

    if (_isLoading) {
      return const SliverFillRemaining(
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_errorMessage != null) {
      return SliverFillRemaining(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(spacing.lg),
            child: ErrorRetryCard(
              message: _errorMessage!,
              onRetry: _loadFirstPage,
            ),
          ),
        ),
      );
    }

    if (_policies.isEmpty) {
      return SliverFillRemaining(
        child: EmptyStateView(
          icon: Icons.directions_car_outlined,
          message: _showArchived
              ? 'Aucun contrat archivé.'
              : 'Aucun contrat actif. Appuyez sur « Ajouter un contrat » pour commencer.',
        ),
      );
    }

    return SliverPadding(
      padding: EdgeInsets.fromLTRB(spacing.lg, 0, spacing.lg, 96),
      sliver: SliverList.builder(
        itemCount: _policies.length + (_hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == _policies.length) {
            return Padding(
              padding: EdgeInsets.symmetric(vertical: spacing.md),
              child: Center(
                child: OutlinedButton(
                  onPressed: _isLoadingMore ? null : _loadMore,
                  child: Text(
                    _isLoadingMore ? 'Chargement...' : 'Charger plus',
                  ),
                ),
              ),
            );
          }

          final policy = _policies[index];
          return _PolicyCard(
            policy: policy,
            onTap: () async {
              await context.push('/contrats/${policy.id}');
              if (mounted) {
                _loadFirstPage();
              }
            },
          );
        },
      ),
    );
  }
}

// Displays a summary card for a single insurance contract.
class _PolicyCard extends StatelessWidget {
  const _PolicyCard({required this.policy, required this.onTap});

  final PolicyModel policy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final expiry = evaluatePolicyExpiry(
      startDate: policy.startDate,
      endDate: policy.endDate,
    );

    final Color badgeColor;
    switch (expiry.state) {
      case PolicyExpiryState.expired:
        badgeColor = Colors.red.shade100;
        break;
      case PolicyExpiryState.expiringSoon:
        badgeColor = Colors.amber.shade100;
        break;
      case PolicyExpiryState.active:
        badgeColor = Colors.green.shade100;
        break;
    }

    final activeDocs = policy.activeDocuments;
    final String docLabel;
    if (activeDocs.isEmpty) {
      docLabel = 'Aucun justificatif';
    } else if (activeDocs.any((d) => d.verificationStatus == 'verifie')) {
      docLabel = 'Vérifié';
    } else {
      docLabel = 'À vérifier';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      policy.insurerName,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      expiry.badgeLabel,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Police : ${policy.policyNumber}'),
              if (policy.vehicle != null) ...[
                const SizedBox(height: 2),
                Text(policy.vehicle!.displayLabel),
              ],
              const SizedBox(height: 6),
              Text(
                'Justificatif : $docLabel',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
