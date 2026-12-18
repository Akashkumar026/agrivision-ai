import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../data/disease_classifier.dart';
import '../data/image_preprocessor.dart';
import '../domain/crop_type.dart';
import '../domain/prediction_result.dart';

typedef ImageBytesPicker = Future<Uint8List?> Function(ImageSource source);
typedef CameraPermissionRequester = Future<bool> Function();

/// Main offline screening screen for AgriVision AI (Step 4).
class DiagnosisScreen extends StatefulWidget {
  const DiagnosisScreen({
    super.key,
    this.classifier,
    this.imageBytesPicker,
    this.cameraPermissionRequester,
  });

  final DiseaseClassifier? classifier;
  final ImageBytesPicker? imageBytesPicker;
  final CameraPermissionRequester? cameraPermissionRequester;

  @override
  State<DiagnosisScreen> createState() => _DiagnosisScreenState();
}

class _DiagnosisScreenState extends State<DiagnosisScreen> {
  late final DiseaseClassifier _classifier;
  late final bool _ownsClassifier;
  final ImagePicker _picker = ImagePicker();

  CropType _selectedCrop = CropType.tomato;
  bool _initializingModel = true;
  String? _modelError;

  bool _processingImage = false;
  Uint8List? _selectedImageBytes;
  DiagnosisResult? _result;
  String? _imageError;

  @override
  void initState() {
    super.initState();
    _ownsClassifier = widget.classifier == null;
    _classifier = widget.classifier ?? LiteRtDiseaseClassifier();
    _initModel();
  }

  Future<void> _initModel() async {
    setState(() {
      _initializingModel = true;
      _modelError = null;
    });
    try {
      await _classifier.initialize();
      if (!mounted) return;
      setState(() => _initializingModel = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializingModel = false;
        _modelError = e.toString();
      });
    }
  }

  @override
  void dispose() {
    if (_ownsClassifier) {
      _classifier.dispose();
    }
    super.dispose();
  }

  Future<bool> _requestCameraPermission() async {
    if (widget.cameraPermissionRequester != null) {
      return widget.cameraPermissionRequester!();
    }
    final status = await Permission.camera.request();
    if (status.isGranted) return true;
    if (status.isPermanentlyDenied && mounted) {
      setState(() {
        _imageError =
            'Camera permission is permanently denied. Enable it in Android App Settings or use Gallery.';
      });
      await openAppSettings();
    } else if (mounted) {
      setState(() {
        _imageError =
            'Camera permission denied. Please grant camera access or choose an image from Gallery.';
      });
    }
    return false;
  }

  Future<Uint8List?> _pickBytes(ImageSource source) async {
    if (widget.imageBytesPicker != null) {
      return widget.imageBytesPicker!(source);
    }
    final xfile = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 95,
    );
    if (xfile == null) return null;
    return xfile.readAsBytes();
  }

  Future<void> _handlePickImage(ImageSource source) async {
    if (_initializingModel || !_classifier.isReady) {
      setState(() {
        _imageError = _modelError ?? 'Offline model is still loading.';
      });
      return;
    }

    setState(() {
      _imageError = null;
    });

    if (source == ImageSource.camera) {
      final granted = await _requestCameraPermission();
      if (!granted) return;
    }

    setState(() => _processingImage = true);
    try {
      final bytes = await _pickBytes(source);
      if (bytes == null) {
        if (!mounted) return;
        setState(() => _processingImage = false);
        return;
      }
      final result = await _classifier.classifyImageBytes(
        bytes,
        selectedCrop: _selectedCrop,
      );
      if (!mounted) return;
      setState(() {
        _selectedImageBytes = bytes;
        _result = result;
        _processingImage = false;
      });
    } on InvalidImageException catch (e) {
      if (!mounted) return;
      setState(() {
        _selectedImageBytes = null;
        _result = null;
        _imageError = e.message;
        _processingImage = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _result = null;
        _imageError = 'Failed to analyze image: $e';
        _processingImage = false;
      });
    }
  }

  Future<void> _reanalyzeForCrop(CropType crop) async {
    setState(() => _selectedCrop = crop);
    if (_selectedImageBytes == null || !_classifier.isReady) return;
    setState(() => _processingImage = true);
    try {
      final result = await _classifier.classifyImageBytes(
        _selectedImageBytes!,
        selectedCrop: crop,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _processingImage = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _imageError = 'Re-evaluation failed: $e';
        _processingImage = false;
      });
    }
  }

  void _resetSelection() {
    setState(() {
      _selectedImageBytes = null;
      _result = null;
      _imageError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          AppConstants.appName,
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Chip(
              backgroundColor: AppTheme.paleGreen,
              side: BorderSide.none,
              label: const Text(
                'OFFLINE',
                style: TextStyle(
                  color: AppTheme.forestGreen,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildModelStatusBanner(),
              const SizedBox(height: 14),
              _buildCropSelectorCard(),
              const SizedBox(height: 14),
              _buildCaptureCard(),
              if (_imageError != null) ...[
                const SizedBox(height: 14),
                _buildErrorCard(_imageError!),
              ],
              if (_processingImage) ...[
                const SizedBox(height: 16),
                const Center(child: CircularProgressIndicator()),
              ],
              if (_selectedImageBytes != null && !_processingImage) ...[
                const SizedBox(height: 14),
                _buildPreviewCard(),
              ],
              if (_result != null && !_processingImage) ...[
                const SizedBox(height: 14),
                _buildQualityCard(_result!.qualityReport),
                const SizedBox(height: 14),
                _result!.isReliable
                    ? _buildSupportedResultCard(_result!)
                    : _buildUncertaintyFallbackCard(_result!),
              ],
              const SizedBox(height: 14),
              _buildLimitationNoticeCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModelStatusBanner() {
    if (_initializingModel) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.paleGreen,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 10),
            Text(
              'Loading offline AI model...',
              style: TextStyle(color: AppTheme.forestGreen),
            ),
          ],
        ),
      );
    }

    if (_modelError != null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.mutedGoldBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.mutedGold),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Offline Model Unavailable',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.warningAmber,
              ),
            ),
            const SizedBox(height: 4),
            Text(_modelError!, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _initModel,
              child: const Text('Retry Load'),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.paleGreen,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.offline_pin_outlined, color: AppTheme.forestGreen, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'On-device model ready (${_classifier.activeModelName ?? "LiteRT"}, 24 classes)',
              style: const TextStyle(
                color: AppTheme.forestGreen,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCropSelectorCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '1. Select Crop (User-Provided)',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Crop selection is user-provided information used to filter the verified 24-class model outputs. The app does not automatically guarantee the image matches this crop.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: CropType.values.map((crop) {
                final selected = crop == _selectedCrop;
                return ChoiceChip(
                  label: Text(crop.displayName),
                  selected: selected,
                  selectedColor: AppTheme.paleGreen,
                  checkmarkColor: AppTheme.forestGreen,
                  labelStyle: TextStyle(
                    color: selected ? AppTheme.forestGreen : AppTheme.textPrimary,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                  side: BorderSide(
                    color: selected ? AppTheme.forestGreen : AppTheme.borderSubtle,
                  ),
                  onSelected: (_) => _reanalyzeForCrop(crop),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCaptureCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '2. Capture or Choose Leaf Photo',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.softSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.borderSubtle),
              ),
              child: const Text(
                'Capture a clear, well-lit close-up of a single leaf. Avoid distant whole-plant shots, heavy shadows, or multiple overlapping leaves.',
                style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _processingImage
                        ? null
                        : () => _handlePickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camera'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _processingImage
                        ? null
                        : () => _handlePickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Gallery'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Selected Image (${_selectedCrop.displayName})',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                TextButton.icon(
                  onPressed: _resetSelection,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Retake'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(
                _selectedImageBytes!,
                height: 220,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQualityCard(ImageQualityReport q) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Local Image Quality Check',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _metricChip('Resolution: ${q.width}x${q.height}'),
                _metricChip('Sharpness: ${q.blurVariance.toStringAsFixed(0)}'),
                _metricChip('Brightness: ${q.meanBrightness.toStringAsFixed(0)}'),
                _metricChip('Leaf area: ${(q.foliageRatio * 100).toStringAsFixed(0)}%'),
              ],
            ),
            if (!q.isAcceptable) ...[
              const SizedBox(height: 8),
              ...q.issues.map(
                (issue) => Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.warning_amber_rounded,
                          size: 16, color: AppTheme.warningAmber),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(issue, style: const TextStyle(fontSize: 12.5)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _metricChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.softSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  Widget _buildSupportedResultCard(DiagnosisResult r) {
    final scorePct = (r.topWithinCrop.softmaxScore * 100).toStringAsFixed(1);
    final marginPct = (r.withinCropMargin * 100).toStringAsFixed(1);
    return Card(
      color: AppTheme.softSurface,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.eco, color: AppTheme.forestGreen),
                const SizedBox(width: 8),
                Text(
                  '${r.selectedCrop.displayName} — Screening Result',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppTheme.forestGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              r.topWithinCrop.diseaseDisplayName,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Model score (un-calibrated softmax): $scorePct%  |  Top-2 margin: $marginPct%  |  ${r.inferenceMs} ms',
              style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
            ),
            if (r.secondWithinCrop != null) ...[
              const SizedBox(height: 4),
              Text(
                'Next candidate in ${r.selectedCrop.displayName}: ${r.secondWithinCrop!.diseaseDisplayName} (${(r.secondWithinCrop!.softmaxScore * 100).toStringAsFixed(1)}%)',
                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.mutedGoldBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.mutedGold.withValues(alpha: 0.7)),
              ),
              child: const Text(
                'Note: Softmax scores are un-calibrated model outputs and do not guarantee accuracy on field photos. Confirm with an agricultural expert before taking action.',
                style: TextStyle(fontSize: 12, color: AppTheme.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUncertaintyFallbackCard(DiagnosisResult r) {
    return Card(
      color: AppTheme.mutedGoldBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppTheme.mutedGold),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.help_outline, color: AppTheme.warningAmber),
                SizedBox(width: 8),
                Text(
                  'Uncertain Prediction — Safe Fallback',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppTheme.warningAmber,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              AppConstants.uncertaintyFallbackMessage,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            ...r.uncertaintyReasons.map(
              (reason) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('• $reason', style: const TextStyle(fontSize: 12.5)),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Inference latency: ${r.inferenceMs} ms (within-crop margin: ${(r.withinCropMargin * 100).toStringAsFixed(1)}%)',
              style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _resetSelection,
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Retake / Choose Another Image'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.mutedGoldBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.mutedGold),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: AppTheme.warningAmber),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  Widget _buildLimitationNoticeCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.pureWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: const Text(
        AppConstants.fieldLimitationNotice,
        style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
      ),
    );
  }
}
