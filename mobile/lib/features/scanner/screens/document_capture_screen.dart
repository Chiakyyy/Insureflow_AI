import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../services/ocr_extraction_service.dart';
import '../services/scanner_image_service.dart';
import 'ocr_verification_screen.dart';

// Captures or imports a document image, allows rotation, and runs local ocr.
class DocumentCaptureScreen extends ConsumerStatefulWidget {
  const DocumentCaptureScreen({
    super.key,
    required this.initialDocumentType,
  });

  final String initialDocumentType;

  @override
  ConsumerState<DocumentCaptureScreen> createState() =>
      _DocumentCaptureScreenState();
}

class _DocumentCaptureScreenState extends ConsumerState<DocumentCaptureScreen> {
  final ImagePicker _picker = ImagePicker();
  late final ScannerImageService _scannerImageService;
  late String _documentType;
  Uint8List? _originalBytes;
  String? _originalFileName;
  PreparedScanImages? _preparedImages;
  int _rotationTurns = 0;
  bool _isProcessing = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // Caches the scanner image service before the widget can be unmounted.
    _scannerImageService = ref.read(scannerImageServiceProvider);
    _documentType = widget.initialDocumentType;
  }

  @override
  void dispose() {
    _scannerImageService.cleanupTempFiles();
    super.dispose();
  }

  // Requests camera capture on user tap and handles permission denial cleanly.
  Future<void> _captureFromCamera() async {
    await _pickImage(ImageSource.camera);
  }

  // Imports an image from the device gallery as a fallback or alternative.
  Future<void> _importFromGallery() async {
    await _pickImage(ImageSource.gallery);
  }

  // Picks an image from the requested source and prepares the ocr working copy.
  Future<void> _pickImage(ImageSource source) async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    try {
      final XFile? picked = await _picker.pickImage(source: source);
      if (picked == null || !mounted) {
        return;
      }

      final bytes = await picked.readAsBytes();
      if (!mounted) {
        return;
      }
      final prepared = await _scannerImageService.prepareScanImages(
        originalBytes: bytes,
        originalFileName: picked.name,
        rotationQuarterTurns: 0,
      );

      if (mounted) {
        setState(() {
          _originalBytes = bytes;
          _originalFileName = picked.name;
          _preparedImages = prepared;
          _rotationTurns = 0;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = error is FormatException
              ? error.message
              : 'Caméra indisponible ou permission refusée. '
                  'Vous pouvez importer depuis la galerie ou saisir manuellement.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  // Rotates the temporary ocr working copy by ninety degrees.
  Future<void> _rotate90() async {
    if (_originalBytes == null || _originalFileName == null) {
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    try {
      final nextTurns = (_rotationTurns + 1) % 4;
      final prepared = await _scannerImageService.prepareScanImages(
        originalBytes: _originalBytes!,
        originalFileName: _originalFileName!,
        rotationQuarterTurns: nextTurns,
      );
      if (mounted) {
        setState(() {
          _rotationTurns = nextTurns;
          _preparedImages = prepared;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  // Runs local ml kit ocr and opens the side-by-side verification screen.
  Future<void> _runOcr() async {
    final prepared = _preparedImages;
    if (prepared == null) {
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    try {
      final result = await ref
          .read(ocrExtractionServiceProvider)
          .extractFromFile(prepared.workingFile, documentType: _documentType);

      if (!mounted) {
        return;
      }

      final confirmed = await Navigator.of(context).push<ConfirmedScanData>(
        MaterialPageRoute(
          builder: (_) => OcrVerificationScreen(
            preparedImages: prepared,
            extractionResult: result,
          ),
        ),
      );

      if (confirmed != null && mounted) {
        await _scannerImageService.cleanupTempFiles();
        if (mounted) {
          Navigator.of(context).pop(confirmed);
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scanner un document (OCR)')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _documentType,
              decoration: const InputDecoration(
                labelText: 'Type de document',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'carte_grise',
                  child: Text('Carte grise'),
                ),
                DropdownMenuItem(
                  value: 'attestation',
                  child: Text('Attestation d’assurance'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    _documentType = value;
                  });
                }
              },
            ),
            const SizedBox(height: 14),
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
              const SizedBox(height: 14),
            ],
            if (_preparedImages == null) ...[
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.document_scanner_outlined, size: 64),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _isProcessing ? null : _captureFromCamera,
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('Ouvrir la caméra'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _isProcessing ? null : _importFromGallery,
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Importer depuis la galerie'),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Saisir manuellement'),
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Image.file(
                    _preparedImages!.workingFile,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isProcessing ? null : _rotate90,
                      icon: const Icon(Icons.rotate_right),
                      label: const Text('Pivoter 90°'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isProcessing
                          ? null
                          : () {
                              setState(() {
                                _preparedImages = null;
                                _originalBytes = null;
                              });
                            },
                      icon: const Icon(Icons.refresh),
                      label: const Text('Reprendre'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _isProcessing ? null : _runOcr,
                icon: const Icon(Icons.text_snippet_outlined),
                label: Text(
                  _isProcessing
                      ? 'Analyse en cours...'
                      : 'Extraire les champs (OCR)',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
