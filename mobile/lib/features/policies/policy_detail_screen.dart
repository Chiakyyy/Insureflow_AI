import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../shared/widgets/sticky_bottom_bar.dart';
import 'policies_repository.dart';
import 'policy_document_service.dart';
import 'policy_models.dart';
import 'policy_status_helper.dart';
import '../ai/services/ai_assistant_service.dart';
import '../ai/widgets/ai_consent_sheet.dart';
import '../notifications/services/expiry_reminder_service.dart';
import '../scanner/screens/document_capture_screen.dart';
import '../scanner/screens/ocr_verification_screen.dart';

// Displays full details, private documents, and actions for a contract.
class PolicyDetailScreen extends ConsumerStatefulWidget {
  const PolicyDetailScreen({super.key, required this.policyId});

  final String policyId;

  @override
  ConsumerState<PolicyDetailScreen> createState() => _PolicyDetailScreenState();
}

class _PolicyDetailScreenState extends ConsumerState<PolicyDetailScreen> {
  bool _isBusy = false;

  // Opens a five-minute signed url for an image dialog or external pdf viewer.
  Future<void> _previewDocument(PolicyDocumentModel doc) async {
    setState(() {
      _isBusy = true;
    });
    try {
      final url = await ref
          .read(policyDocumentServiceProvider)
          .createSignedPreviewUrl(doc.filePath);

      if (!mounted) {
        return;
      }

      if (doc.isPdf) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      } else {
        await showDialog<void>(
          context: context,
          builder: (context) => Dialog(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppBar(
                  title: Text(doc.fileName),
                  automaticallyImplyLeading: false,
                  actions: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                SizedBox(
                  height: 360,
                  child: InteractiveViewer(
                    child: Image.network(url, fit: BoxFit.contain),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible d’ouvrir le justificatif.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
        });
      }
    }
  }

  // Picks a file and uploads it as a new or replacement policy document.
  Future<void> _uploadOrReplace(
    PolicyModel policy, {
    String? replacingDocumentId,
  }) async {
    setState(() {
      _isBusy = true;
    });
    try {
      final service = ref.read(policyDocumentServiceProvider);
      final file = await service.pickAndValidateFile();
      if (file == null) {
        return;
      }

      await service.uploadDocument(
        file: file,
        policyId: policy.id,
        vehicleId: policy.vehicleId,
        documentType: 'attestation',
        replacingDocumentId: replacingDocumentId,
      );
      ref.invalidate(policyDetailProvider(widget.policyId));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException
                  ? error.message
                  : 'Impossible d’envoyer le justificatif.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
        });
      }
    }
  }

  // Confirms and archives the contract instead of deleting it.
  Future<void> _confirmArchive(PolicyModel policy) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Archiver le contrat ?'),
        content: const Text(
          'Le contrat sera déplacé dans les archives pour préserver l’historique.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Archiver'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    await ref.read(policiesRepositoryProvider).archivePolicy(policy.id);
    await ref.read(expiryReminderServiceProvider).cancelForPolicy(policy.id);
    ref.invalidate(homePolicyAlertsProvider);
    if (mounted) {
      context.pop();
    }
  }

  // Calls optional server ai to explain declared policy coverages.
  Future<void> _explainWarrantyWithAi(PolicyModel policy) async {
    if (_isBusy) {
      return;
    }
    final consented = await showAiConsentSheet(context, ref);
    if (!consented || !mounted) {
      return;
    }

    setState(() => _isBusy = true);
    try {
      final result =
          await ref.read(aiAssistantServiceProvider).invokeAiFunction(
        'ai-explain-warranty',
        {
          'policy_id': policy.id,
          'coverages': policy.coverages,
          'deductible_amount': policy.deductibleAmount,
          'consent_accepted': true,
          'idempotency_key': AiAssistantService.newIdempotencyKey(),
        },
      );
      ref.invalidate(aiQuotaProvider);
      if (!mounted) {
        return;
      }

      final summary = (result['summary'] as String?) ?? '';
      final clauses = (result['clauses'] as List<dynamic>?) ?? const [];

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Explication pédagogique des garanties',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Explication pédagogique indicative — ne confirme aucune prise en charge réelle.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(summary),
                  const SizedBox(height: 12),
                  ...clauses.map((raw) {
                    final clause = Map<String, dynamic>.from(raw as Map);
                    return Card(
                      child: ListTile(
                        title: Text(clause['title']?.toString() ?? ''),
                        subtitle: Text(
                          '${clause['plain_explanation'] ?? ''}\n'
                          'Exclusions courantes : ${clause['common_exclusions_note'] ?? ''}',
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is StateError
                  ? error.message
                  : 'Assistant IA indisponible.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(policyDetailProvider(widget.policyId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Détail du contrat'),
        actions: [
          IconButton(
            onPressed: () async {
              await context.push('/contrats/${widget.policyId}/modifier');
              ref.invalidate(policyDetailProvider(widget.policyId));
            },
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      bottomNavigationBar: detailAsync.maybeWhen(
        data: (policy) => policy == null
            ? null
            : StickyBottomBar(
                child: FilledButton.icon(
                  onPressed: () =>
                      context.push('/sinistres/nouveau?policyId=${policy.id}'),
                  icon: const Icon(Icons.assignment_late_outlined),
                  label: const Text('Déclarer un sinistre'),
                ),
              ),
        orElse: () => null,
      ),
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(
          child: OutlinedButton(
            onPressed: () =>
                ref.invalidate(policyDetailProvider(widget.policyId)),
            child: const Text('Réessayer'),
          ),
        ),
        data: (policy) {
          if (policy == null) {
            return const Center(child: Text('Contrat introuvable.'));
          }

          final expiry = evaluatePolicyExpiry(
            startDate: policy.startDate,
            endDate: policy.endDate,
          );

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (expiry.warningBanner != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: expiry.state == PolicyExpiryState.expired
                        ? Colors.red.shade50
                        : Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(expiry.warningBanner!),
                ),
                const SizedBox(height: 14),
              ],
              Text(
                policy.insurerName,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text('Référence police : ${policy.policyNumber}'),
              Text(
                'Validité déclarée : '
                '${policy.startDate.toIso8601String().split('T').first} → '
                '${policy.endDate.toIso8601String().split('T').first}',
              ),
              if (policy.deductibleAmount != null)
                Text(
                  'Franchise (à titre informatif) : '
                  '${policy.deductibleAmount!.toStringAsFixed(0)} MAD',
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: policy.coverages
                    .map((c) => Chip(label: Text(c)))
                    .toList(),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed:
                      _isBusy ? null : () => _explainWarrantyWithAi(policy),
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Expliquer mes garanties (IA)'),
                ),
              ),
              if (policy.vehicle != null) ...[
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.directions_car_outlined),
                    title: Text(policy.vehicle!.displayLabel),
                    subtitle: Text(
                      'Année : ${policy.vehicle!.year ?? 'Non renseignée'}',
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              // Wraps the section header and action buttons cleanly on narrow screens.
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Text(
                    'Justificatifs privés',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  TextButton.icon(
                    onPressed: _isBusy
                        ? null
                        : () async {
                            final confirmed = await Navigator.of(context)
                                .push<ConfirmedScanData>(
                              MaterialPageRoute(
                                builder: (_) => const DocumentCaptureScreen(
                                  initialDocumentType: 'attestation',
                                ),
                              ),
                            );
                            if (confirmed == null || !mounted) {
                              return;
                            }
                            setState(() {
                              _isBusy = true;
                            });
                            try {
                              await ref
                                  .read(policyDocumentServiceProvider)
                                  .uploadDocument(
                                    file: PickedPolicyFile(
                                      fileName: confirmed.originalFileName,
                                      bytes: confirmed.originalBytes,
                                      mimeType: confirmed.originalMimeType,
                                    ),
                                    policyId: policy.id,
                                    vehicleId: policy.vehicleId,
                                    documentType: confirmed.documentType,
                                  );
                              ref.invalidate(
                                policyDetailProvider(widget.policyId),
                              );
                            } finally {
                              if (mounted) {
                                setState(() {
                                  _isBusy = false;
                                });
                              }
                            }
                          },
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: const Text('Scanner un document (OCR)'),
                  ),
                  TextButton.icon(
                    onPressed: _isBusy ? null : () => _uploadOrReplace(policy),
                    icon: const Icon(Icons.add),
                    label: const Text('Ajouter'),
                  ),
                ],
              ),
              if (policy.activeDocuments.isEmpty)
                const Text('Aucun justificatif actif.')
              else
                ...policy.activeDocuments.map(
                  (doc) => Card(
                    child: ListTile(
                      leading: Icon(
                        doc.isPdf ? Icons.picture_as_pdf : Icons.image_outlined,
                      ),
                      // Prevents long filenames from overflowing the trailing action icons.
                      title: Text(
                        doc.fileName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text('Statut : ${doc.verificationStatus}'),
                      trailing: Wrap(
                        spacing: 4,
                        children: [
                          IconButton(
                            onPressed:
                                _isBusy ? null : () => _previewDocument(doc),
                            icon: const Icon(Icons.visibility_outlined),
                          ),
                          IconButton(
                            onPressed: _isBusy
                                ? null
                                : () => _uploadOrReplace(
                                      policy,
                                      replacingDocumentId: doc.id,
                                    ),
                            icon: const Icon(Icons.swap_horiz),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (policy.archivedDocuments.isNotEmpty) ...[
                const SizedBox(height: 8),
                ExpansionTile(
                  title: Text(
                    'Historique des justificatifs (${policy.archivedDocuments.length})',
                  ),
                  children: policy.archivedDocuments
                      .map(
                        (doc) => ListTile(
                          title: Text(doc.fileName),
                          subtitle: const Text('Remplacé (archivé)'),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 10),
              if (!policy.isArchived)
                OutlinedButton.icon(
                  onPressed: _isBusy ? null : () => _confirmArchive(policy),
                  icon: const Icon(Icons.archive_outlined),
                  label: const Text('Archiver le contrat'),
                ),
            ],
          );
        },
      ),
    );
  }
}
