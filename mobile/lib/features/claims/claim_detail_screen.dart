import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../policies/policies_repository.dart';
import 'claim_models.dart';
import 'claims_repository.dart';

// Displays claim details, pending document requests, complements, and timeline.
class ClaimDetailScreen extends ConsumerStatefulWidget {
  const ClaimDetailScreen({super.key, required this.claimId});

  final String claimId;

  @override
  ConsumerState<ClaimDetailScreen> createState() => _ClaimDetailScreenState();
}

class _ClaimDetailScreenState extends ConsumerState<ClaimDetailScreen> {
  bool _isUploading = false;

  // Picks a file and submits it via add-claim-complement.
  Future<void> _uploadComplement(
    ClaimModel claim, {
    String? documentRequestId,
  }) async {
    setState(() {
      _isUploading = true;
    });

    try {
      final file =
          await ref.read(policyDocumentServiceProvider).pickAndValidateFile();
      if (file == null) {
        return;
      }

      final repo = ref.read(claimsRepositoryProvider);
      final path = await repo.uploadClaimFile(
        folderKey: claim.id,
        fileName: file.fileName,
        bytes: file.bytes,
        mimeType: file.mimeType,
      );

      await repo.addClaimComplement({
        'claim_id': claim.id,
        'document_request_id': documentRequestId,
        'attachment': {
          'attachment_type': 'complement',
          'file_path': path,
          'file_name': file.fileName,
          'mime_type': file.mimeType,
          'file_size_bytes': file.bytes.length,
        },
      });

      ref.invalidate(claimDetailProvider(widget.claimId));
      ref.invalidate(homeClaimsSummaryProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible d’envoyer la pièce complémentaire.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(claimDetailProvider(widget.claimId));

    return Scaffold(
      appBar: AppBar(title: const Text('Détail du sinistre')),
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(
          child: OutlinedButton(
            onPressed: () => ref.invalidate(claimDetailProvider(widget.claimId)),
            child: const Text('Réessayer'),
          ),
        ),
        data: (claim) {
          if (claim == null) {
            return const Center(child: Text('Dossier introuvable.'));
          }

          final pendingRequests = claim.documentRequests
              .where((req) => req.status == 'non_traite')
              .toList();

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(claimDetailProvider(widget.claimId));
              await ref.read(claimDetailProvider(widget.claimId).future);
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    claim.reference,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Chip(label: Text(claim.statusLabel)),
                ],
              ),
              if (claim.isOutOfPolicyDates) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Alerte : la date du sinistre est hors des dates déclarées du contrat.',
                  ),
                ),
              ],
              if (claim.status == 'accepte_simulation' ||
                  claim.status == 'refuse_simulation') ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Décision simulée : ${claim.statusLabel}'
                    '${claim.decisionReason != null ? ' — ${claim.decisionReason}' : ''}',
                  ),
                ),
              ],
              if (pendingRequests.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Demandes de pièces en attente',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                ...pendingRequests.map(
                  (req) => Card(
                    color: Colors.amber.shade50,
                    child: ListTile(
                      title: Text(req.documentType),
                      subtitle: Text(req.comment),
                      trailing: FilledButton(
                        onPressed: _isUploading
                            ? null
                            : () => _uploadComplement(
                                  claim,
                                  documentRequestId: req.id,
                                ),
                        child: const Text('Répondre'),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'Récit initial (verrouillé après envoi)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(claim.initialNarrative),
              ),
              const SizedBox(height: 14),
              if (claim.status != 'cloture')
                OutlinedButton.icon(
                  onPressed:
                      _isUploading ? null : () => _uploadComplement(claim),
                  icon: const Icon(Icons.add_circle_outline),
                  label: Text(
                    _isUploading
                        ? 'Envoi en cours...'
                        : 'Ajouter une pièce ou un complément horodaté',
                  ),
                ),
              const SizedBox(height: 16),
              Text(
                'Pièces jointes (${claim.attachments.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              ...claim.attachments.map(
                (att) => ListTile(
                  leading: const Icon(Icons.attach_file),
                  title: Text(att.fileName),
                  subtitle: Text(
                    att.isComplement ? 'Complément' : att.attachmentType,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Chronologie du dossier',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              ...claim.statusHistory.map(
                (entry) => ListTile(
                  leading: const Icon(Icons.history),
                  title: Text(entry.toStatus),
                  subtitle: Text(
                    '${entry.actorRole} • '
                    '${entry.createdAt.toIso8601String().split('T').first}'
                    '${entry.reason != null ? ' — ${entry.reason}' : ''}',
                  ),
                ),
              ),
            ],
            ),
          );
        },
      ),
    );
  }
}
