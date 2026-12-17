import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/widgets/sticky_bottom_bar.dart';
import '../../ai/services/ai_assistant_service.dart';
import '../../ai/widgets/ai_consent_sheet.dart';
import '../services/ocr_extraction_service.dart';
import '../services/scanner_image_service.dart';

// Holds the human-confirmed fields and untouched original proof bytes.
class ConfirmedScanData {
  const ConfirmedScanData({
    required this.documentType,
    required this.originalBytes,
    required this.originalFileName,
    required this.originalMimeType,
    this.plateNumber,
    this.vin,
    this.year,
    this.brand,
    this.model,
    this.insurerName,
    this.policyNumber,
    this.startDate,
    this.endDate,
  });

  final String documentType;
  final Uint8List originalBytes;
  final String originalFileName;
  final String originalMimeType;
  final String? plateNumber;
  final String? vin;
  final int? year;
  final String? brand;
  final String? model;
  final String? insurerName;
  final String? policyNumber;
  final DateTime? startDate;
  final DateTime? endDate;
}

// Displays the scanned document side-by-side with an editable verification form.
class OcrVerificationScreen extends ConsumerStatefulWidget {
  const OcrVerificationScreen({
    super.key,
    required this.preparedImages,
    required this.extractionResult,
  });

  final PreparedScanImages preparedImages;
  final OcrExtractionResult extractionResult;

  @override
  ConsumerState<OcrVerificationScreen> createState() =>
      _OcrVerificationScreenState();
}

class _OcrVerificationScreenState extends ConsumerState<OcrVerificationScreen> {
  bool _isAiLoading = false;
  final _plateController = TextEditingController();
  final _vinController = TextEditingController();
  final _yearController = TextEditingController();
  final _brandController = TextEditingController();
  final _modelController = TextEditingController();
  final _insurerController = TextEditingController();
  final _policyNumberController = TextEditingController();
  DateTime? _startDate;
  DateTime? _endDate;

  @override
  void initState() {
    super.initState();
    final r = widget.extractionResult;
    _plateController.text = r.plateNumber ?? '';
    _vinController.text = r.vin ?? '';
    _yearController.text = r.year?.toString() ?? '';
    _brandController.text = r.brand ?? '';
    _modelController.text = r.model ?? '';
    _insurerController.text = r.insurerName ?? '';
    _policyNumberController.text = r.policyNumber ?? '';
    _startDate = r.startDate;
    _endDate = r.endDate;
  }

  @override
  void dispose() {
    _plateController.dispose();
    _vinController.dispose();
    _yearController.dispose();
    _brandController.dispose();
    _modelController.dispose();
    _insurerController.dispose();
    _policyNumberController.dispose();
    super.dispose();
  }

  // Opens a date picker for detected or missing policy dates.
  Future<void> _pickDate({required bool isStart}) async {
    final initial =
        (isStart ? _startDate : _endDate) ?? DateTime.now();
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

  // Returns the confirmed fields and original proof bytes to the caller.
  void _confirm() {
    Navigator.of(context).pop(
      ConfirmedScanData(
        documentType: widget.extractionResult.documentType,
        originalBytes: widget.preparedImages.originalBytes,
        originalFileName: widget.preparedImages.originalFileName,
        originalMimeType: widget.preparedImages.originalMimeType,
        plateNumber: _emptyToNull(_plateController.text),
        vin: _emptyToNull(_vinController.text),
        year: int.tryParse(_yearController.text.trim()),
        brand: _emptyToNull(_brandController.text),
        model: _emptyToNull(_modelController.text),
        insurerName: _emptyToNull(_insurerController.text),
        policyNumber: _emptyToNull(_policyNumberController.text),
        startDate: _startDate,
        endDate: _endDate,
      ),
    );
  }

  String? _emptyToNull(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  // Calls optional server ai to structure redacted latin ocr text.
  Future<void> _structureWithAi() async {
    if (_isAiLoading || widget.extractionResult.rawText.trim().isEmpty) {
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
        'ai-structure-ocr',
        {
          'raw_text': widget.extractionResult.rawText,
          'document_type': widget.extractionResult.documentType,
          'consent_accepted': true,
          'idempotency_key': AiAssistantService.newIdempotencyKey(),
        },
      );
      ref.invalidate(aiQuotaProvider);
      if (!mounted) {
        return;
      }

      setState(() {
        if (_plateController.text.trim().isEmpty &&
            result['immatriculation'] != null) {
          _plateController.text = result['immatriculation'].toString();
        }
        if (_brandController.text.trim().isEmpty && result['marque'] != null) {
          _brandController.text = result['marque'].toString();
        }
        if (_modelController.text.trim().isEmpty && result['modele'] != null) {
          _modelController.text = result['modele'].toString();
        }
        if (_yearController.text.trim().isEmpty && result['annee'] != null) {
          _yearController.text = result['annee'].toString();
        }
        if (_vinController.text.trim().isEmpty && result['vin'] != null) {
          _vinController.text = result['vin'].toString();
        }
        if (_insurerController.text.trim().isEmpty &&
            result['compagnie'] != null) {
          _insurerController.text = result['compagnie'].toString();
        }
        if (_policyNumberController.text.trim().isEmpty &&
            result['numero_police'] != null) {
          _policyNumberController.text = result['numero_police'].toString();
        }
        if (_startDate == null && result['date_debut'] != null) {
          _startDate = DateTime.tryParse(result['date_debut'].toString());
        }
        if (_endDate == null && result['date_fin'] != null) {
          _endDate = DateTime.tryParse(result['date_fin'].toString());
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Champs vides complétés par suggestion IA.'),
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
        setState(() => _isAiLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Vérification OCR')),
      bottomNavigationBar: StickyBottomBar(
        child: Row(
          children: [
            if (widget.extractionResult.rawText.trim().isNotEmpty) ...[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isAiLoading ? null : _structureWithAi,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: Text(
                    _isAiLoading ? 'Analyse IA...' : 'Structurer avec l’IA',
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: FilledButton.icon(
                onPressed: _confirm,
                icon: const Icon(Icons.check),
                label: const Text('Confirmer et enregistrer'),
              ),
            ),
          ],
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 720;
          final preview = _buildPreviewPane();
          final form = _buildFormPane();

          if (isWide) {
            return Row(
              children: [
                Expanded(child: preview),
                const VerticalDivider(width: 1),
                Expanded(child: form),
              ],
            );
          }

          return Column(
            children: [
              SizedBox(height: 220, child: preview),
              const Divider(height: 1),
              Expanded(child: form),
            ],
          );
        },
      ),
    );
  }

  // Renders the zoomable working image preview.
  Widget _buildPreviewPane() {
    return Container(
      color: Colors.black12,
      child: InteractiveViewer(
        child: Center(
          child: Image.file(
            widget.preparedImages.workingFile,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }

  // Renders the editable verification form and raw ocr text panel.
  Widget _buildFormPane() {
    final isCarteGrise = widget.extractionResult.documentType == 'carte_grise';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.amber.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.amber.shade300),
          ),
          child: const Text(
            'OCR local (alphabet latin uniquement). Vérifiez les champs extraits '
            'et complétez manuellement les mentions en arabe ou illisibles.',
            style: TextStyle(fontSize: 13),
          ),
        ),
        if (widget.extractionResult.statusMessage != null) ...[
          const SizedBox(height: 10),
          Text(
            widget.extractionResult.statusMessage!,
            style: const TextStyle(color: Colors.orange),
          ),
        ],
        const SizedBox(height: 14),
        if (isCarteGrise) ...[
          _field(_plateController, 'Immatriculation'),
          _field(_brandController, 'Marque'),
          _field(_modelController, 'Modèle'),
          _field(
            _yearController,
            'Année',
            keyboardType: TextInputType.number,
          ),
          _field(_vinController, 'VIN (17 caractères)'),
        ] else ...[
          _field(_insurerController, 'Compagnie d’assurance'),
          _field(_policyNumberController, 'Référence police'),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _pickDate(isStart: true),
                  child: Text(
                    _startDate == null
                        ? 'Début : À compléter'
                        : 'Début : ${_startDate!.toIso8601String().split('T').first}',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _pickDate(isStart: false),
                  child: Text(
                    _endDate == null
                        ? 'Fin : À compléter'
                        : 'Fin : ${_endDate!.toIso8601String().split('T').first}',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (widget.extractionResult.rawText.isNotEmpty)
          ExpansionTile(
            title: const Text('Voir le texte brut détecté'),
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(widget.extractionResult.rawText),
              ),
            ],
          ),
        const SizedBox(height: 16),
        if (widget.extractionResult.rawText.trim().isNotEmpty) ...[
          OutlinedButton.icon(
            onPressed: _isAiLoading ? null : _structureWithAi,
            icon: const Icon(Icons.auto_awesome_outlined),
            label: Text(
              _isAiLoading ? 'Analyse IA...' : 'Structurer avec l’IA',
            ),
          ),
          const SizedBox(height: 10),
        ],
        FilledButton.icon(
          onPressed: _confirm,
          icon: const Icon(Icons.check),
          label: const Text('Confirmer et enregistrer'),
        ),
      ],
    );
  }

  // Builds a text field marking empty extracted values as to be completed.
  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          hintText: 'À compléter',
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }
}
