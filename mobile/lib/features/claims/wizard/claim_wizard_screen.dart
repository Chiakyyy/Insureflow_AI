import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/network/internet_check_service.dart';
import '../../../shared/widgets/horizontal_stage_stepper.dart';
import '../../../shared/widgets/sticky_bottom_bar.dart';
import '../../ai/services/ai_assistant_service.dart';
import '../../ai/widgets/ai_consent_sheet.dart';
import '../../policies/policies_repository.dart';
import '../../policies/policy_document_service.dart';
import '../../policies/policy_models.dart';
import '../../policies/policy_status_helper.dart';
import '../claims_repository.dart';
import '../offline/offline_drafts_db.dart';
import '../offline/offline_drafts_repository.dart';

// Holds a queued initial attachment before claim submission.
class _QueuedClaimAttachment {
  const _QueuedClaimAttachment({
    required this.attachmentType,
    required this.fileName,
    required this.bytes,
    required this.mimeType,
  });

  final String attachmentType;
  final String fileName;
  final Uint8List bytes;
  final String mimeType;
}

// Guides the policyholder through the six-step claim declaration flow.
class ClaimWizardScreen extends ConsumerStatefulWidget {
  const ClaimWizardScreen({
    super.key,
    this.initialPolicyId,
    this.initialDraftId,
  });

  final String? initialPolicyId;
  final String? initialDraftId;

  @override
  ConsumerState<ClaimWizardScreen> createState() => _ClaimWizardScreenState();
}

class _ClaimWizardScreenState extends ConsumerState<ClaimWizardScreen> {
  final _picker = ImagePicker();
  final _locationController = TextEditingController();
  final _driverNameController = TextEditingController();
  final _narrativeController = TextEditingController();
  final _thirdPartyNameController = TextEditingController();
  final _thirdPartyPlateController = TextEditingController();
  final _thirdPartyInsurerController = TextEditingController();
  final _witnessesController = TextEditingController();

  int _step = 0;
  List<PolicyModel> _policies = [];
  bool _loadingPolicies = true;
  bool _usingOfflinePolicies = false;
  PolicyModel? _selectedPolicy;

  String _claimType = 'materiel';
  bool _isSafetyBlockedType = false;
  // Clamps initial incident time slightly in the past to avoid clock skew.
  DateTime _incidentAt = DateTime.now().subtract(const Duration(minutes: 1));
  double? _latitude;
  double? _longitude;
  bool _isLocating = false;
  String? _gpsFeedback;
  String _driverType = 'assure';
  bool _vehicleDrivable = true;
  bool _thirdPartyIdentified = false;
  String _reportType = 'aucun';

  final List<_QueuedClaimAttachment> _attachments = [];
  String _selectedAttachmentType = 'photo_dommage';

  bool _confirmedAccuracy = false;
  bool _isSubmitting = false;
  bool _isAiLoading = false;
  String? _errorMessage;
  late final String _draftId =
      widget.initialDraftId ?? 'drf_${DateTime.now().microsecondsSinceEpoch}';
  late String _idempotencyKey = 'clm_${DateTime.now().microsecondsSinceEpoch}';
  Map<String, dynamic>? _receipt;

  @override
  void initState() {
    super.initState();
    _loadPolicies();
  }

  @override
  void dispose() {
    _locationController.dispose();
    _driverNameController.dispose();
    _narrativeController.dispose();
    _thirdPartyNameController.dispose();
    _thirdPartyPlateController.dispose();
    _thirdPartyInsurerController.dispose();
    _witnessesController.dispose();
    super.dispose();
  }

  // Loads active policies and any existing local draft to resume.
  Future<void> _loadPolicies() async {
    try {
      final result = await ref
          .read(policiesRepositoryProvider)
          .fetchActivePoliciesWithOfflineFallback();
      final list = result.policies;
      if (widget.initialDraftId != null) {
        await _restoreDraft(widget.initialDraftId!, list);
      }
      if (mounted) {
        setState(() {
          _policies = list;
          _usingOfflinePolicies = result.fromOfflineCache;
          if (_selectedPolicy == null && widget.initialPolicyId != null) {
            _selectedPolicy = list
                .where((p) => p.id == widget.initialPolicyId)
                .firstOrNull;
          }
          _selectedPolicy ??= list.firstOrNull;
          _loadingPolicies = false;
        });
      }
    } catch (_) {
      if (widget.initialDraftId != null) {
        await _restoreDraft(widget.initialDraftId!, const []);
      }
      if (mounted) {
        setState(() {
          _loadingPolicies = false;
          _errorMessage = 'Impossible de charger vos contrats.';
        });
      }
    }
  }

  // Restores form fields and attachments from a saved local draft.
  Future<void> _restoreDraft(String draftId, List<PolicyModel> policies) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      return;
    }
    final draft = await ref
        .read(offlineDraftsDbProvider)
        .fetchDraftById(user.id, draftId);
    if (draft == null || !mounted) {
      return;
    }

    _idempotencyKey = draft.idempotencyKey;
    _selectedPolicy = policies.where((p) => p.id == draft.policyId).firstOrNull;
    if (draft.claimType != null) {
      _claimType = draft.claimType!;
    }
    if (draft.incidentAt != null) {
      _incidentAt = DateTime.tryParse(draft.incidentAt!) ?? _incidentAt;
    }
    _locationController.text = draft.locationLabel ?? '';
    _latitude = draft.latitude;
    _longitude = draft.longitude;
    if (draft.driverType != null) {
      _driverType = draft.driverType!;
    }
    _driverNameController.text = draft.driverName ?? '';
    _vehicleDrivable = draft.vehicleDrivable;
    _narrativeController.text = draft.initialNarrative ?? '';
    _thirdPartyIdentified = draft.thirdPartyIdentified;
    _thirdPartyNameController.text =
        (draft.thirdPartyInfo?['name'] as String?) ?? '';
    _thirdPartyPlateController.text =
        (draft.thirdPartyInfo?['plate'] as String?) ?? '';
    _thirdPartyInsurerController.text =
        (draft.thirdPartyInfo?['insurer'] as String?) ?? '';
    _witnessesController.text = draft.witnessesInfo ?? '';
    if (draft.reportType != null) {
      _reportType = draft.reportType!;
    }

    for (final att in draft.attachments) {
      final file = File(att.localFilePath);
      if (await file.exists()) {
        _attachments.add(
          _QueuedClaimAttachment(
            attachmentType: att.attachmentType,
            fileName: att.fileName,
            bytes: await file.readAsBytes(),
            mimeType: att.mimeType,
          ),
        );
      }
    }
  }

  // Saves the current wizard state and attachments as a private local draft.
  Future<void> _saveLocalDraft() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      return;
    }
    final db = ref.read(offlineDraftsDbProvider);
    final savedAttachments = <OfflineDraftAttachment>[];

    for (var i = 0; i < _attachments.length; i++) {
      final item = _attachments[i];
      final localPath = await db.savePrivateAttachmentBytes(
        ownerId: user.id,
        draftId: _draftId,
        fileName: item.fileName,
        bytes: item.bytes,
      );
      savedAttachments.add(
        OfflineDraftAttachment(
          id: '${_draftId}_att_$i',
          draftId: _draftId,
          ownerId: user.id,
          attachmentType: item.attachmentType,
          localFilePath: localPath,
          fileName: item.fileName,
          mimeType: item.mimeType,
          fileSizeBytes: item.bytes.length,
        ),
      );
    }

    final draft = OfflineClaimDraft(
      id: _draftId,
      ownerId: user.id,
      idempotencyKey: _idempotencyKey,
      policyId: _selectedPolicy?.id,
      vehicleId: _selectedPolicy?.vehicleId,
      claimType: _claimType,
      incidentAt: _incidentAt.toUtc().toIso8601String(),
      locationLabel: _locationController.text.trim(),
      latitude: _latitude,
      longitude: _longitude,
      driverType: _driverType,
      driverName: _driverType == 'autre'
          ? _driverNameController.text.trim()
          : null,
      vehicleDrivable: _vehicleDrivable,
      initialNarrative: _narrativeController.text.trim(),
      thirdPartyIdentified: _thirdPartyIdentified,
      thirdPartyInfo: _thirdPartyIdentified
          ? {
              'name': _thirdPartyNameController.text.trim(),
              'plate': _thirdPartyPlateController.text.trim(),
              'insurer': _thirdPartyInsurerController.text.trim(),
            }
          : null,
      witnessesInfo: _witnessesController.text.trim().isEmpty
          ? null
          : _witnessesController.text.trim(),
      reportType: _reportType,
      syncStatus: 'non_envoye',
      updatedAt: DateTime.now().toUtc(),
    );

    await db.saveDraft(draft: draft, attachments: savedAttachments);
    ref.invalidate(offlineDraftsProvider);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Brouillon local enregistré.')),
      );
    }
  }

  // Requests foreground gps coordinates with explicit user feedback.
  Future<void> _attachGps() async {
    setState(() {
      _isLocating = true;
      _gpsFeedback = null;
    });

    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        if (mounted) {
          setState(() {
            _gpsFeedback =
                'La localisation GPS est désactivée sur votre téléphone. '
                'Activez-la ou saisissez l’adresse manuellement.';
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'La localisation GPS est désactivée sur votre téléphone.',
              ),
              action: SnackBarAction(
                label: 'Activer',
                onPressed: Geolocator.openLocationSettings,
              ),
            ),
          );
        }
        return;
      }

      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied) {
        if (mounted) {
          setState(() {
            _gpsFeedback =
                'Autorisation de localisation refusée. '
                'Vous pouvez réessayer ou saisir le lieu manuellement.';
          });
        }
        return;
      }
      if (perm == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _gpsFeedback =
                'Permission de localisation bloquée dans les paramètres. '
                'Saisissez le lieu manuellement ou ouvrez les réglages.';
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Permission de localisation bloquée dans les paramètres.',
              ),
              action: SnackBarAction(
                label: 'Paramètres',
                onPressed: Geolocator.openAppSettings,
              ),
            ),
          );
        }
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 10),
        ),
      );
      if (mounted) {
        setState(() {
          _latitude = pos.latitude;
          _longitude = pos.longitude;
          _gpsFeedback = null;
          // Auto-fills location label when empty or holding an older gps tag.
          final currentText = _locationController.text.trim();
          if (currentText.isEmpty || currentText.startsWith('Position GPS (')) {
            _locationController.text =
                'Position GPS (${pos.latitude.toStringAsFixed(5)}, '
                '${pos.longitude.toStringAsFixed(5)})';
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _gpsFeedback =
              'Impossible d’obtenir la position GPS. '
              'Saisissez le lieu manuellement.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLocating = false;
        });
      }
    }
  }

  // Opens date and time pickers sequentially and validates against now.
  Future<void> _pickIncidentDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _incidentAt,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (date == null || !mounted) {
      return;
    }

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_incidentAt),
    );
    if (!mounted) {
      return;
    }

    final combined = DateTime(
      date.year,
      date.month,
      date.day,
      time?.hour ?? _incidentAt.hour,
      time?.minute ?? _incidentAt.minute,
    );

    if (combined.isAfter(DateTime.now())) {
      setState(() {
        _errorMessage =
            'La date et l’heure du sinistre ne peuvent pas être dans le futur.';
      });
      return;
    }

    setState(() {
      _errorMessage = null;
      _incidentAt = combined;
    });
  }

  // Formats a timestamp as dd/mm/yyyy à hh:mm.
  String _formatDateTime(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$d/$m/${dt.year} à $h:$min';
  }

  // Picks a photo from camera or gallery and queues it up to five files.
  Future<void> _pickImage(ImageSource source) async {
    if (_attachments.length >= 5) {
      return;
    }
    final picked = await _picker.pickImage(source: source);
    if (picked == null || !mounted) {
      return;
    }
    final bytes = await picked.readAsBytes();
    if (bytes.length > PolicyDocumentService.maxFileSizeBytes) {
      setState(() {
        _errorMessage = 'Le fichier dépasse la limite de 5 Mo.';
      });
      return;
    }
    final mime = PolicyDocumentService.detectMimeType(bytes) ?? 'image/jpeg';
    setState(() {
      _errorMessage = null;
      _attachments.add(
        _QueuedClaimAttachment(
          attachmentType: _selectedAttachmentType,
          fileName: picked.name,
          bytes: bytes,
          mimeType: mime,
        ),
      );
    });
  }

  // Picks a pdf or image file via file picker and queues it.
  Future<void> _pickDocument() async {
    if (_attachments.length >= 5) {
      return;
    }
    try {
      final file = await ref
          .read(policyDocumentServiceProvider)
          .pickAndValidateFile();
      if (file == null || !mounted) {
        return;
      }
      setState(() {
        _errorMessage = null;
        _attachments.add(
          _QueuedClaimAttachment(
            attachmentType: _selectedAttachmentType,
            fileName: file.fileName,
            bytes: file.bytes,
            mimeType: file.mimeType,
          ),
        );
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = error is FormatException
              ? error.message
              : 'Impossible de joindre le fichier.';
        });
      }
    }
  }

  // Computes recommended missing documents for step four and step five.
  List<String> _computeMissingDocuments() {
    final missing = <String>[];
    if (!_attachments.any((a) => a.attachmentType == 'photo_dommage')) {
      missing.add('Photo des dommages');
    }
    if (_reportType != 'aucun' &&
        !_attachments.any(
          (a) => a.attachmentType == 'constat' || a.attachmentType == 'pv',
        )) {
      missing.add('Constat amiable ou PV');
    }
    return missing;
  }

  // Uploads queued files and invokes the idempotent submit-claim function.
  Future<void> _submit() async {
    if (!_confirmedAccuracy || _selectedPolicy == null || _isSubmitting) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final hasNet =
        await ref.read(internetCheckServiceProvider).hasInternetAccess();
    if (!hasNet) {
      await _saveLocalDraft();
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _errorMessage =
              'Mode hors ligne : brouillon enregistré localement. '
              'Vous pourrez l’envoyer dès le retour du réseau.';
        });
      }
      return;
    }

    try {
      final repo = ref.read(claimsRepositoryProvider);
      final uploaded = <Map<String, dynamic>>[];

      for (final item in _attachments) {
        final path = await repo.uploadClaimFile(
          folderKey: _idempotencyKey,
          fileName: item.fileName,
          bytes: item.bytes,
          mimeType: item.mimeType,
        );
        uploaded.add({
          'attachment_type': item.attachmentType,
          'file_path': path,
          'file_name': item.fileName,
          'mime_type': item.mimeType,
          'file_size_bytes': item.bytes.length,
        });
      }

      final result = await repo.submitClaim({
        'idempotency_key': _idempotencyKey,
        'policy_id': _selectedPolicy!.id,
        'vehicle_id': _selectedPolicy!.vehicleId,
        'claim_type': _claimType,
        'incident_at': _incidentAt.toUtc().toIso8601String(),
        'location_label': _locationController.text.trim(),
        'latitude': _latitude,
        'longitude': _longitude,
        'driver_type': _driverType,
        'driver_name': _driverType == 'autre'
            ? _driverNameController.text.trim()
            : null,
        'vehicle_drivable': _vehicleDrivable,
        'initial_narrative': _narrativeController.text.trim(),
        'third_party_identified': _thirdPartyIdentified,
        'third_party_info': _thirdPartyIdentified
            ? {
                'name': _thirdPartyNameController.text.trim(),
                'plate': _thirdPartyPlateController.text.trim(),
                'insurer': _thirdPartyInsurerController.text.trim(),
              }
            : null,
        'witnesses_info': _witnessesController.text.trim().isEmpty
            ? null
            : _witnessesController.text.trim(),
        'report_type': _reportType,
        'missing_documents': _computeMissingDocuments(),
        'attachments': uploaded,
      });

      ref.invalidate(homeClaimsSummaryProvider);
      if (mounted) {
        setState(() {
          _receipt = result;
        });
      }
    } catch (error) {
      if (mounted) {
        final detail = error is StateError
            ? '${error.message} '
            : 'Erreur lors de l’envoi. ';
        setState(() {
          _errorMessage =
              '${detail}Vous pouvez réessayer sans risque de doublon.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  // Calls optional server ai to reformulate the draft narrative before submit.
  Future<void> _reformulateWithAi() async {
    final original = _narrativeController.text.trim();
    if (original.length < 15 || _isAiLoading) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Saisissez au moins 15 caractères avant de demander une reformulation.',
          ),
        ),
      );
      return;
    }

    final consented = await showAiConsentSheet(context, ref);
    if (!consented || !mounted) {
      return;
    }

    setState(() => _isAiLoading = true);
    try {
      final result =
          await ref.read(aiAssistantServiceProvider).invokeAiFunction(
        'ai-reformulate-narrative',
        {
          'narrative': original,
          'claim_type': _claimType,
          'consent_accepted': true,
          'idempotency_key': AiAssistantService.newIdempotencyKey(),
        },
      );
      ref.invalidate(aiQuotaProvider);
      if (!mounted) {
        return;
      }

      final proposed = (result['reformulated_narrative'] as String?) ?? '';
      final disclaimer = (result['disclaimer'] as String?) ??
          'Suggestion indicative sans valeur contractuelle.';
      if (proposed.isEmpty) {
        return;
      }

      final accept = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Proposition de reformulation (IA)'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Récit original :',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(original),
                const SizedBox(height: 12),
                const Text(
                  'Proposition reformulée :',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(proposed),
                const SizedBox(height: 12),
                Text(
                  disclaimer,
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Conserver mon récit original'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Utiliser la proposition'),
            ),
          ],
        ),
      );

      if (accept == true && mounted) {
        setState(() {
          _narrativeController.text = proposed;
        });
      }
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
        setState(() => _isAiLoading = false);
      }
    }
  }

  // Advances to the next wizard step after validating the current step.
  void _nextStep() {
    setState(() {
      _errorMessage = null;
    });

    if (_step == 0 && _selectedPolicy == null) {
      return;
    }
    if (_step == 1) {
      if (_isSafetyBlockedType) {
        return;
      }
      if (_incidentAt.isAfter(DateTime.now())) {
        setState(() {
          _errorMessage = 'La date du sinistre ne peut pas être dans le futur.';
        });
        return;
      }
      if (_locationController.text.trim().isEmpty) {
        setState(() {
          _errorMessage = 'Veuillez indiquer le lieu du sinistre.';
        });
        return;
      }
    }
    if (_step == 2 && _narrativeController.text.trim().isEmpty) {
      setState(() {
        _errorMessage = 'Veuillez décrire les circonstances du sinistre.';
      });
      return;
    }

    if (_step < 5) {
      setState(() {
        _step += 1;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_receipt != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Déclaration transmise')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  size: 64,
                  color: Colors.green,
                ),
                const SizedBox(height: 16),
                Text(
                  'Référence : ${_receipt!['reference']}',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text('Statut : ${_receipt!['status']}'),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => context.go('/sinistres/${_receipt!['id']}'),
                  child: const Text('Voir le dossier'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Déclarer un sinistre (${_step + 1}/6)'),
        actions: [
          // Saves current wizard progress as a private local draft.
          TextButton.icon(
            onPressed: _isSubmitting ? null : _saveLocalDraft,
            icon: const Icon(Icons.save_outlined),
            label: const Text('Brouillon'),
          ),
        ],
      ),
      body: _loadingPolicies
          ? const Center(child: CircularProgressIndicator())
          : _policies.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Aucun contrat actif. Ajoutez d’abord un véhicule et un contrat.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => context.push('/contrats/nouveau'),
                      child: const Text('Ajouter un contrat'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                LinearProgressIndicator(value: (_step + 1) / 6),
                if (_errorMessage != null)
                  Container(
                    width: double.infinity,
                    color: Colors.red.shade50,
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(color: Colors.red.shade900),
                    ),
                  ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: _buildStepBody(),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        if (_step > 0)
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _isSubmitting
                                  ? null
                                  : () => setState(() => _step -= 1),
                              child: const Text('Précédent'),
                            ),
                          ),
                        if (_step > 0) const SizedBox(width: 12),
                        Expanded(
                          child: _step < 5
                              ? FilledButton(
                                  onPressed: _isSafetyBlockedType
                                      ? null
                                      : _nextStep,
                                  child: const Text('Suivant'),
                                )
                              : FilledButton(
                                  onPressed:
                                      (_confirmedAccuracy && !_isSubmitting)
                                      ? _submit
                                      : null,
                                  child: Text(
                                    _isSubmitting
                                        ? 'Envoi en cours...'
                                        : 'Transmettre la déclaration',
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  // Renders the active step content.
  Widget _buildStepBody() {
    switch (_step) {
      case 0:
        return _buildStepContract();
      case 1:
        return _buildStepEvent();
      case 2:
        return _buildStepCircumstances();
      case 3:
        return _buildStepAttachments();
      case 4:
        return _buildStepReview();
      default:
        return _buildStepSubmit();
    }
  }

  // Builds step one for selecting the contract and vehicle.
  Widget _buildStepContract() {
    final policy = _selectedPolicy!;
    final expiry = evaluatePolicyExpiry(
      startDate: policy.startDate,
      endDate: policy.endDate,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_usingOfflinePolicies) ...[
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Mode hors ligne — ${_policies.length} contrat(s) chargé(s) '
              'depuis le cache local.',
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
        DropdownButtonFormField<String>(
          initialValue: policy.id,
          decoration: const InputDecoration(
            labelText: 'Contrat concerné',
            border: OutlineInputBorder(),
          ),
          items: _policies
              .map(
                (p) => DropdownMenuItem(
                  value: p.id,
                  child: Text('${p.insurerName} • ${p.policyNumber}'),
                ),
              )
              .toList(),
          onChanged: (value) {
            setState(() {
              _selectedPolicy = _policies.firstWhere(
                (item) => item.id == value,
              );
            });
          },
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            title: Text(policy.vehicle?.displayLabel ?? 'Véhicule'),
            subtitle: Text('Validité : ${expiry.badgeLabel}'),
          ),
        ),
      ],
    );
  }

  // Builds step two for event type, date, location, and driver details.
  Widget _buildStepEvent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Dommages matériels'),
              selected: !_isSafetyBlockedType && _claimType == 'materiel',
              onSelected: (_) => setState(() {
                _isSafetyBlockedType = false;
                _claimType = 'materiel';
              }),
            ),
            ChoiceChip(
              label: const Text('Bris de glace'),
              selected: !_isSafetyBlockedType && _claimType == 'bris_de_glace',
              onSelected: (_) => setState(() {
                _isSafetyBlockedType = false;
                _claimType = 'bris_de_glace';
              }),
            ),
            ChoiceChip(
              label: const Text('Vol du véhicule'),
              selected: _isSafetyBlockedType && _claimType == 'vol',
              onSelected: (_) => setState(() {
                _isSafetyBlockedType = true;
                _claimType = 'vol';
              }),
            ),
            ChoiceChip(
              label: const Text('Dommages corporels'),
              selected: _isSafetyBlockedType && _claimType == 'corporel',
              onSelected: (_) => setState(() {
                _isSafetyBlockedType = true;
                _claimType = 'corporel';
              }),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_isSafetyBlockedType) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.red.shade200),
            ),
            child: const Text(
              'Consigne de sécurité : mettez-vous en sécurité, contactez les '
              'services de secours (15 / 19 / 177) et votre assureur sans délai. '
              'Ce type de sinistre est traité hors démonstration MVP.',
            ),
          ),
        ] else ...[
          OutlinedButton.icon(
            onPressed: _pickIncidentDateTime,
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(
              'Date et heure du sinistre : ${_formatDateTime(_incidentAt)}',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _locationController,
            decoration: const InputDecoration(
              labelText: 'Lieu du sinistre',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isLocating ? null : _attachGps,
                  icon: const Icon(Icons.location_on_outlined),
                  label: Text(
                    _isLocating
                        ? 'Recherche de la position...'
                        : _latitude == null
                        ? 'Joindre ma position GPS actuelle'
                        : 'Position jointe : ${_latitude!.toStringAsFixed(4)}, '
                              '${_longitude!.toStringAsFixed(4)}',
                  ),
                ),
              ),
              if (_latitude != null && _longitude != null) ...[
                const SizedBox(width: 8),
                // Clears attached gps coordinates and placeholder label.
                IconButton(
                  tooltip: 'Retirer la position GPS',
                  onPressed: () {
                    setState(() {
                      _latitude = null;
                      _longitude = null;
                      if (_locationController.text.trim().startsWith(
                        'Position GPS (',
                      )) {
                        _locationController.clear();
                      }
                    });
                  },
                  icon: const Icon(Icons.close),
                ),
              ],
            ],
          ),
          if (_gpsFeedback != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(_gpsFeedback!, style: const TextStyle(fontSize: 13)),
            ),
          ],
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'assure', label: Text('Assuré')),
              ButtonSegment(value: 'autre', label: Text('Autre conducteur')),
            ],
            selected: {_driverType},
            onSelectionChanged: (s) => setState(() => _driverType = s.first),
          ),
          if (_driverType == 'autre') ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _driverNameController,
              decoration: const InputDecoration(
                labelText: 'Nom du conducteur',
                border: OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Véhicule roulant'),
            value: _vehicleDrivable,
            onChanged: (v) => setState(() => _vehicleDrivable = v),
          ),
        ],
      ],
    );
  }

  // Builds step three for narrative, third-party, witnesses, and report type.
  Widget _buildStepCircumstances() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _narrativeController,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Récit des faits',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _isAiLoading ? null : _reformulateWithAi,
            icon: const Icon(Icons.auto_awesome_outlined),
            label: Text(
              _isAiLoading
                  ? 'Reformulation...'
                  : 'Reformuler mon récit (IA)',
            ),
          ),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Tiers identifié'),
          value: _thirdPartyIdentified,
          onChanged: (v) => setState(() => _thirdPartyIdentified = v),
        ),
        if (_thirdPartyIdentified) ...[
          TextFormField(
            controller: _thirdPartyNameController,
            decoration: const InputDecoration(
              labelText: 'Nom du tiers (facultatif)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _thirdPartyPlateController,
            decoration: const InputDecoration(
              labelText: 'Immatriculation du tiers (facultatif)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _thirdPartyInsurerController,
            decoration: const InputDecoration(
              labelText: 'Assureur du tiers (facultatif)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
        ],
        TextFormField(
          controller: _witnessesController,
          decoration: const InputDecoration(
            labelText: 'Témoins (facultatif)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _reportType,
          decoration: const InputDecoration(
            labelText: 'Constat / PV',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(
              value: 'constat_amiable',
              child: Text('Constat amiable signé'),
            ),
            DropdownMenuItem(
              value: 'pv_police',
              child: Text('PV de police / gendarmerie'),
            ),
            DropdownMenuItem(
              value: 'aucun',
              child: Text('Aucun pour l’instant'),
            ),
          ],
          onChanged: (v) {
            if (v != null) {
              setState(() => _reportType = v);
            }
          },
        ),
      ],
    );
  }

  // Builds step four for attaching up to five initial files.
  Widget _buildStepAttachments() {
    final missing = _computeMissingDocuments();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_usingOfflinePolicies) ...[
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Mode hors ligne — ${_policies.length} contrat(s) chargé(s) '
              'depuis le cache local.',
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
        DropdownButtonFormField<String>(
          initialValue: _selectedAttachmentType,
          decoration: const InputDecoration(
            labelText: 'Catégorie de pièce',
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(
              value: 'photo_dommage',
              child: Text('Photo des dommages'),
            ),
            DropdownMenuItem(value: 'constat', child: Text('Constat amiable')),
            DropdownMenuItem(value: 'pv', child: Text('PV')),
            DropdownMenuItem(value: 'carte_grise', child: Text('Carte grise')),
            DropdownMenuItem(value: 'attestation', child: Text('Attestation')),
            DropdownMenuItem(
              value: 'permis',
              child: Text('Permis de conduire'),
            ),
          ],
          onChanged: (v) {
            if (v != null) {
              setState(() => _selectedAttachmentType = v);
            }
          },
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _attachments.length >= 5
                  ? null
                  : () => _pickImage(ImageSource.camera),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Caméra'),
            ),
            OutlinedButton.icon(
              onPressed: _attachments.length >= 5
                  ? null
                  : () => _pickImage(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Galerie'),
            ),
            OutlinedButton.icon(
              onPressed: _attachments.length >= 5 ? null : _pickDocument,
              icon: const Icon(Icons.attach_file),
              label: const Text('PDF / Fichier'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (missing.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Pièces recommandées manquantes : ${missing.join(', ')}',
            ),
          ),
        const SizedBox(height: 10),
        ..._attachments.map(
          (item) => Card(
            child: ListTile(
              title: Text(item.fileName),
              subtitle: Text(item.attachmentType),
              trailing: IconButton(
                onPressed: () => setState(() => _attachments.remove(item)),
                icon: const Icon(Icons.delete_outline),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // Builds step five for reviewing all entered facts and alerts.
  Widget _buildStepReview() {
    final policy = _selectedPolicy!;
    final incidentDay = _incidentAt.toIso8601String().split('T').first;
    final startDay = policy.startDate.toIso8601String().split('T').first;
    final endDay = policy.endDate.toIso8601String().split('T').first;
    final outOfDates =
        incidentDay.compareTo(startDay) < 0 ||
        incidentDay.compareTo(endDay) > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (outOfDates)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'Alerte : la date du sinistre est hors des dates déclarées du contrat.',
            ),
          ),
        Text('Contrat : ${policy.insurerName} (${policy.policyNumber})'),
        Text('Type : $_claimType'),
        Text('Date : $incidentDay'),
        Text('Lieu : ${_locationController.text.trim()}'),
        Text('Pièces jointes : ${_attachments.length} / 5'),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.auto_awesome_outlined),
            title: const Text('Reformuler mon récit (IA)'),
            subtitle: const Text(
              'Assistance optionnelle pour structurer votre récit avant envoi.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _isAiLoading ? null : _reformulateWithAi,
          ),
        ),
      ],
    );
  }

  // Builds step six for final confirmation and idempotent transmission.
  Widget _buildStepSubmit() {
    return CheckboxListTile(
      value: _confirmedAccuracy,
      onChanged: _isSubmitting
          ? null
          : (v) => setState(() => _confirmedAccuracy = v ?? false),
      title: const Text(
        'Je confirme que ces informations sont exactes pour cette déclaration de démonstration.',
      ),
    );
  }
}
