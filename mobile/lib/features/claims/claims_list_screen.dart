import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'claim_models.dart';
import 'claims_repository.dart';
import 'offline/offline_drafts_db.dart';
import 'offline/offline_drafts_repository.dart';

// Displays the paginated list of claims with status filter chips.
class ClaimsListScreen extends ConsumerStatefulWidget {
  const ClaimsListScreen({super.key});

  @override
  ConsumerState<ClaimsListScreen> createState() => _ClaimsListScreenState();
}

class _ClaimsListScreenState extends ConsumerState<ClaimsListScreen> {
  static const int _pageSize = 20;
  static const List<MapEntry<String?, String>> _filters = [
    MapEntry(null, 'Tous'),
    MapEntry('declare', 'Déclarés'),
    MapEntry('en_verification', 'En vérification'),
    MapEntry('pieces_complementaires', 'Pièces demandées'),
    MapEntry('expertise', 'Expertise'),
    MapEntry('cloture', 'Clôturés'),
  ];

  String? _selectedStatus;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _currentPage = 0;
  String? _errorMessage;
  List<ClaimModel> _claims = [];

  @override
  void initState() {
    super.initState();
    _loadFirstPage();
  }

  // Loads the first page of claims for the selected status filter.
  Future<void> _loadFirstPage() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _currentPage = 0;
      _hasMore = true;
    });

    try {
      final items = await ref.read(claimsRepositoryProvider).fetchClaimsPage(
            statusFilter: _selectedStatus,
            page: 0,
            pageSize: _pageSize,
          );
      if (mounted) {
        setState(() {
          _claims = items;
          _hasMore = items.length == _pageSize;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Impossible de charger vos sinistres.';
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

  // Appends the next page of claims when available.
  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) {
      return;
    }

    setState(() {
      _isLoadingMore = true;
    });

    try {
      final nextPage = _currentPage + 1;
      final items = await ref.read(claimsRepositoryProvider).fetchClaimsPage(
            statusFilter: _selectedStatus,
            page: nextPage,
            pageSize: _pageSize,
          );
      if (mounted) {
        setState(() {
          _currentPage = nextPage;
          _claims = [..._claims, ...items];
          _hasMore = items.length == _pageSize;
        });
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
    final draftsAsync = ref.watch(offlineDraftsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Sinistres')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/sinistres/nouveau');
          if (mounted) {
            _loadFirstPage();
          }
        },
        icon: const Icon(Icons.add),
        label: const Text('Déclarer un sinistre'),
      ),
      body: Column(
        children: [
          draftsAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (drafts) {
              if (drafts.isEmpty) {
                return const SizedBox.shrink();
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                    child: Text(
                      'Brouillons hors ligne (${drafts.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  ...drafts.map(
                    (draft) => Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      color: Colors.amber.shade50,
                      child: ListTile(
                        title: Text(
                          draft.locationLabel?.isNotEmpty == true
                              ? draft.locationLabel!
                              : 'Brouillon sans lieu',
                        ),
                        subtitle: Text(
                          '${draft.syncStatusLabel} • '
                          '${draft.attachments.length} pièce(s)',
                        ),
                        trailing: Wrap(
                          spacing: 4,
                          children: [
                            IconButton(
                              tooltip: 'Reprendre / Modifier',
                              onPressed: () => context.push(
                                '/sinistres/nouveau?draftId=${draft.id}',
                              ),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            IconButton(
                              tooltip: 'Envoyer maintenant',
                              onPressed: () async {
                                try {
                                  await ref
                                      .read(offlineDraftsSyncProvider)
                                      .sendDraftNow(draft);
                                  if (mounted) {
                                    _loadFirstPage();
                                  }
                                } catch (_) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Échec de l’envoi. Réessayez plus tard.',
                                        ),
                                      ),
                                    );
                                  }
                                }
                              },
                              icon: const Icon(Icons.cloud_upload_outlined),
                            ),
                            IconButton(
                              tooltip: 'Supprimer',
                              onPressed: () async {
                                await ref
                                    .read(offlineDraftsDbProvider)
                                    .deleteDraft(draft.ownerId, draft.id);
                                ref.invalidate(offlineDraftsProvider);
                              },
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: _filters.map((entry) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(entry.value),
                    selected: _selectedStatus == entry.key,
                    onSelected: (_) {
                      setState(() {
                        _selectedStatus = entry.key;
                      });
                      _loadFirstPage();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  // Renders loading, error, empty, or paginated claim cards.
  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: OutlinedButton(
          onPressed: _loadFirstPage,
          child: const Text('Réessayer'),
        ),
      );
    }

    if (_claims.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Aucun sinistre déclaré pour ce filtre.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadFirstPage,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        itemCount: _claims.length + (_hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == _claims.length) {
            return Center(
              child: OutlinedButton(
                onPressed: _isLoadingMore ? null : _loadMore,
                child: Text(_isLoadingMore ? 'Chargement...' : 'Charger plus'),
              ),
            );
          }

          final claim = _claims[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              title: Text(claim.reference),
              subtitle: Text(
                '${claim.statusLabel} • '
                '${claim.incidentAt.toIso8601String().split('T').first}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await context.push('/sinistres/${claim.id}');
                if (mounted) {
                  _loadFirstPage();
                }
              },
            ),
          );
        },
      ),
    );
  }
}
