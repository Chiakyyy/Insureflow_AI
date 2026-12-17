import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'policies_repository.dart';
import 'policy_document_service.dart';
import '../notifications/services/expiry_reminder_service.dart';
import '../scanner/screens/document_capture_screen.dart';
import '../scanner/screens/ocr_verification_screen.dart';
import '../scanner/services/scanner_image_service.dart';

// Holds a queued private document waiting to be uploaded on contract save.
class PendingPolicyDocument {
  const PendingPolicyDocument({
    required this.documentType,
    required this.file,
  });

  final String documentType;
  final PickedPolicyFile file;
}

// Provides a form to create or edit a vehicle and its insurance policy.
class PolicyFormScreen extends ConsumerStatefulWidget {
  const PolicyFormScreen({super.key, this.policyId});

  final String? policyId;

  @override
  ConsumerState<PolicyFormScreen> createState() => _PolicyFormScreenState();
}

class _PolicyFormScreenState extends ConsumerState<PolicyFormScreen> {
  static const List<String> _insurerSuggestions = [
    'Wafa Assurance (Démo)',
    'Allianz Maroc (Démo)',
    'AtlantaSanad (Démo)',
  ];
  static const List<String> _availableCoverages = [
    'RC',
    'Dommages',
    'Bris de glace',
    'Vol',
    'Assistance',
  ];

  final _formKey = GlobalKey<FormState>();
  final _insurerController = TextEditingController();
  final _policyNumberController = TextEditingController();
  final _deductibleController = TextEditingController();

  final _plateController = TextEditingController();
  final _brandController = TextEditingController();
  final _modelController = TextEditingController();
  final _yearController = TextEditingController();
  final _vinController = TextEditingController();

  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now().add(const Duration(days: 365));
  final Set<String> _selectedCoverages = {'RC'};
  String? _selectedVehicleId;
  bool _createNewVehicle = true;

  final List<PendingPolicyDocument> _pendingDocuments = [];
  String _selectedDocType = 'attestation';
  bool _isInitializing = false;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.policyId != null) {
      _loadExistingPolicy(widget.policyId!);
    }
  }

  @override
  void dispose() {
    _insurerController.dispose();
    _policyNumberController.dispose();
    _deductibleController.dispose();
    _plateController.dispose();
    _brandController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    _vinController.dispose();
    super.dispose();
  }

  // Loads an existing policy when editing an already saved contract.
  Future<void> _loadExistingPolicy(String policyId) async {
    setState(() {
      _isInitializing = true;
    });
    try {
      final policy =
          await ref.read(policiesRepositoryProvider).fetchPolicyDetail(policyId);
      if (policy != null && mounted) {
        setState(() {
          _selectedVehicleId = policy.vehicleId;
          _createNewVehicle = false;
          _insurerController.text = policy.insurerName;
          _policyNumberController.text = policy.policyNumber;
          _startDate = policy.startDate;
          _endDate = policy.endDate;
          _selectedCoverages
            ..clear()
            ..addAll(policy.coverages);
          if (policy.deductibleAmount != null) {
            _deductibleController.text =
                policy.deductibleAmount!.toStringAsFixed(0);
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Impossible de charger le contrat à modifier.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isInitializing = false;
        });
      }
    }
  }

  // Opens a date picker for either the policy start or end date.
  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        if (isStart) {
          _startDate = picked;
        } else {
          _endDate = picked;
        }
      });
    }
  }

  // Picks and validates a private pdf or image attachment.
  Future<void> _pickAttachment() async {
    setState(() {
      _errorMessage = null;
    });
    try {
      final file =
          await ref.read(policyDocumentServiceProvider).pickAndValidateFile();
      if (file != null && mounted) {
        setState(() {
          _queuePendingDocument(_selectedDocType, file);
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = error is FormatException
              ? error.message
              : 'Impossible de sélectionner le fichier.';
        });
      }
    }
  }

  // Queues a document and replaces only an earlier pending item of the same type.
  void _queuePendingDocument(String documentType, PickedPolicyFile file) {
    _pendingDocuments.removeWhere((item) => item.documentType == documentType);
    _pendingDocuments.add(
      PendingPolicyDocument(documentType: documentType, file: file),
    );
  }

  // Returns a french label for a pending document type.
  String _docTypeLabel(String documentType) {
    switch (documentType) {
      case 'carte_grise':
        return 'Carte grise';
      case 'attestation':
        return 'Attestation d’assurance';
      case 'contrat_pdf':
        return 'Contrat PDF';
      default:
        return 'Justificatif';
    }
  }

  // Opens the smart scanner and applies confirmed ocr fields to the form.
  Future<void> _openScanner() async {
    final confirmed = await Navigator.of(context).push<ConfirmedScanData>(
      MaterialPageRoute(
        builder: (_) => DocumentCaptureScreen(
          initialDocumentType: _selectedDocType == 'carte_grise'
              ? 'carte_grise'
              : 'attestation',
        ),
      ),
    );
    if (confirmed == null || !mounted) {
      return;
    }

    setState(() {
      _selectedDocType = confirmed.documentType;
      _queuePendingDocument(
        confirmed.documentType,
        PickedPolicyFile(
          fileName: confirmed.originalFileName,
          bytes: confirmed.originalBytes,
          mimeType: confirmed.originalMimeType,
        ),
      );
      if (confirmed.documentType == 'carte_grise') {
        if (confirmed.plateNumber != null) {
          _createNewVehicle = true;
          _plateController.text = confirmed.plateNumber!;
        }
        if (confirmed.brand != null) {
          _brandController.text = confirmed.brand!;
        }
        if (confirmed.model != null) {
          _modelController.text = confirmed.model!;
        }
        if (confirmed.year != null) {
          _yearController.text = confirmed.year!.toString();
        }
        if (confirmed.vin != null) {
          _vinController.text = confirmed.vin!;
        }
      } else {
        if (confirmed.insurerName != null) {
          _insurerController.text = confirmed.insurerName!;
        }
        if (confirmed.policyNumber != null) {
          _policyNumberController.text = confirmed.policyNumber!;
        }
        if (confirmed.startDate != null) {
          _startDate = confirmed.startDate!;
        }
        if (confirmed.endDate != null) {
          _endDate = confirmed.endDate!;
        }
      }
    });
  }

  // Validates and saves the vehicle, policy, and optional document.
  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (_endDate.isBefore(_startDate)) {
      setState(() {
        _errorMessage =
            'La date de fin doit être postérieure ou égale à la date de début.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final repo = ref.read(policiesRepositoryProvider);
      String vehicleId;

      if (_createNewVehicle || _selectedVehicleId == null) {
        final parsedYear = _yearController.text.trim().isEmpty
            ? null
            : int.tryParse(_yearController.text.trim());
        final vehicle = await repo.createVehicle(
          plateNumber: _plateController.text,
          brand: _brandController.text,
          model: _modelController.text,
          year: parsedYear,
          vin: _vinController.text,
        );
        vehicleId = vehicle.id;
      } else {
        vehicleId = _selectedVehicleId!;
      }

      final deductible = _deductibleController.text.trim().isEmpty
          ? null
          : double.tryParse(
              _deductibleController.text.trim().replaceAll(',', '.'),
            );

      final savedPolicy = await repo.upsertPolicy(
        policyId: widget.policyId,
        vehicleId: vehicleId,
        insurerName: _insurerController.text,
        policyNumber: _policyNumberController.text,
        startDate: _startDate,
        endDate: _endDate,
        coverages: _selectedCoverages.toList(),
        deductibleAmount: deductible,
      );

      for (final pending in _pendingDocuments) {
        await ref.read(policyDocumentServiceProvider).uploadDocument(
              file: pending.file,
              policyId: savedPolicy.id,
              vehicleId: vehicleId,
              documentType: pending.documentType,
            );
      }

      if (ref.read(expiryRemindersEnabledProvider)) {
        await ref
            .read(expiryReminderServiceProvider)
            .scheduleForPolicy(savedPolicy);
      }

      _pendingDocuments.clear();
      await ref.read(scannerImageServiceProvider).cleanupTempFiles();
      ref.invalidate(activeVehiclesProvider);
      ref.invalidate(homePolicyAlertsProvider);
      if (widget.policyId != null) {
        ref.invalidate(policyDetailProvider(widget.policyId!));
      }

      if (mounted) {
        context.pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Impossible d’enregistrer le contrat.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehiclesAsync = ref.watch(activeVehiclesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.policyId == null ? 'Nouveau contrat' : 'Modifier le contrat',
        ),
      ),
      body: _isInitializing
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Saisie manuelle : le scan caméra et l’OCR seront branchés sur ce formulaire en Phase P3.',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _isSaving ? null : _openScanner,
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('Scanner un document (OCR)'),
                    ),
                    const SizedBox(height: 16),
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(color: Colors.red.shade900),
                        ),
                      ),
                      OutlinedButton.icon(
                      onPressed: _isSaving ? null : _openScanner,
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('Scanner un document (OCR)'),
                    ),
                    const SizedBox(height: 16),
                    ],
                    vehiclesAsync.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (_, _) => const SizedBox.shrink(),
                      data: (vehicles) {
                        if (vehicles.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Créer un nouveau véhicule'),
                              value: _createNewVehicle,
                              onChanged: (value) {
                                setState(() {
                                  _createNewVehicle = value;
                                  if (!value && _selectedVehicleId == null) {
                                    _selectedVehicleId = vehicles.first.id;
                                  }
                                });
                              },
                            ),
                            if (!_createNewVehicle) ...[
                              DropdownButtonFormField<String>(
                                initialValue:
                                    _selectedVehicleId ?? vehicles.first.id,
                                decoration: const InputDecoration(
                                  labelText: 'Véhicule existant',
                                  border: OutlineInputBorder(),
                                ),
                                items: vehicles
                                    .map(
                                      (v) => DropdownMenuItem(
                                        value: v.id,
                                        child: Text(v.displayLabel),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (value) {
                                  setState(() {
                                    _selectedVehicleId = value;
                                  });
                                },
                              ),
                              const SizedBox(height: 14),
                            ],
                          ],
                        );
                      },
                    ),
                    if (_createNewVehicle) ...[
                      Text(
                        'Véhicule',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _plateController,
                        decoration: const InputDecoration(
                          labelText: 'Immatriculation',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Champ requis.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _brandController,
                        decoration: const InputDecoration(
                          labelText: 'Marque',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Champ requis.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _modelController,
                        decoration: const InputDecoration(
                          labelText: 'Modèle',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Champ requis.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _yearController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Année (facultatif)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _vinController,
                        decoration: const InputDecoration(
                          labelText: 'VIN (facultatif)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                    Text(
                      'Contrat d’assurance',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: _insurerSuggestions
                          .map(
                            (name) => ActionChip(
                              label: Text(name),
                              onPressed: () {
                                _insurerController.text = name;
                              },
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _insurerController,
                      decoration: const InputDecoration(
                        labelText: 'Compagnie d’assurance',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Champ requis.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _policyNumberController,
                      decoration: const InputDecoration(
                        labelText: 'Référence police',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Champ requis.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _pickDate(isStart: true),
                            child: Text(
                              'Début : ${_startDate.toIso8601String().split('T').first}',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _pickDate(isStart: false),
                            child: Text(
                              'Fin : ${_endDate.toIso8601String().split('T').first}',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text('Garanties déclarées'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: _availableCoverages.map((coverage) {
                        final selected = _selectedCoverages.contains(coverage);
                        return FilterChip(
                          label: Text(coverage),
                          selected: selected,
                          onSelected: (value) {
                            setState(() {
                              if (value) {
                                _selectedCoverages.add(coverage);
                              } else {
                                _selectedCoverages.remove(coverage);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _deductibleController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Franchise (MAD, facultatif)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Justificatifs privés à joindre',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedDocType,
                      decoration: const InputDecoration(
                        labelText: 'Type de document',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'attestation',
                          child: Text('Attestation d’assurance'),
                        ),
                        DropdownMenuItem(
                          value: 'carte_grise',
                          child: Text('Carte grise'),
                        ),
                        DropdownMenuItem(
                          value: 'contrat_pdf',
                          child: Text('Contrat PDF'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            _selectedDocType = value;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _isSaving ? null : _pickAttachment,
                      icon: const Icon(Icons.attach_file),
                      label: const Text(
                        'Joindre un PDF ou une image (max 5 Mo)',
                      ),
                    ),
                    if (_pendingDocuments.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      ..._pendingDocuments.map((pending) {
                        final sizeKb =
                            (pending.file.bytes.length / 1024).ceil();
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: const Icon(Icons.description_outlined),
                            title: Text(
                              pending.file.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${_docTypeLabel(pending.documentType)} • $sizeKb Ko',
                            ),
                            trailing: IconButton(
                              tooltip: 'Supprimer',
                              onPressed: _isSaving
                                  ? null
                                  : () {
                                      setState(() {
                                        _pendingDocuments.remove(pending);
                                      });
                                    },
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ),
                        );
                      }),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _isSaving ? null : _submit,
                      child: Text(
                        _isSaving
                            ? 'Enregistrement...'
                            : 'Enregistrer le contrat',
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
