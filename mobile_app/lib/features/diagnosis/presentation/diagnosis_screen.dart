import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../data/disease_classifier.dart';
import '../data/image_preprocessor.dart';
import '../domain/crop_type.dart';
import '../domain/prediction_result.dart';

typedef ImageBytesPicker = Future<Uint8List?> Function(ImageSource source);
typedef CameraPermissionRequester = Future<bool> Function();

/// Main offline screening screen for AgriVision AI (Step 4 & Step 5 safe link).
class DiagnosisScreen extends StatefulWidget {
  const DiagnosisScreen({
    super.key,
    this.classifier,
    this.imageBytesPicker,
    this.cameraPermissionRequester,
    this.selectedCrop = CropType.tomato,
    this.onCropChanged,
    this.onOpenGeneralCropGuide,
  });

  final DiseaseClassifier? classifier;
  final ImageBytesPicker? imageBytesPicker;
  final CameraPermissionRequester? cameraPermissionRequester;
  final CropType selectedCrop;
  final ValueChanged<CropType>? onCropChanged;
  final ValueChanged<CropType>? onOpenGeneralCropGuide;

  @override
  State<DiagnosisScreen> createState() => _DiagnosisScreenState();
}

class _DiagnosisScreenState extends State<DiagnosisScreen> {
  late final DiseaseClassifier _classifier;
  late final bool _ownsClassifier;
  final ImagePicker _picker = ImagePicker();

  late CropType _selectedCrop;
  bool _initializingModel = true;
  String? _modelError;

  bool _processingImage = false;
  Uint8List? _selectedImageBytes;
  DiagnosisResult? _result;
  String? _imageError;

  @override
  void initState() {
    super.initState();
    _selectedCrop = widget.selectedCrop;
    _ownsClassifier = widget.classifier == null;
    _classifier = widget.classifier ?? LiteRtDiseaseClassifier();
    _initModel();
  }

  @override
  void didUpdateWidget(covariant DiagnosisScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedCrop != oldWidget.selectedCrop &&
        widget.selectedCrop != _selectedCrop) {
      _selectedCrop = widget.selectedCrop;
    }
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
    if (_processingImage) return;
    setState(() => _selectedCrop = crop);
    widget.onCropChanged?.call(crop);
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

  void _showExpertDialog(BuildContext context, AppLocalizations l10n) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('expert_dialog_title')),
        content: Text(l10n.t('expert_dialog_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.t('close_btn')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildModelStatusBanner(l10n),
          const SizedBox(height: 14),
          _buildCropSelectorCard(l10n),
          const SizedBox(height: 14),
          _buildCaptureCard(l10n),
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
            _buildPreviewCard(l10n),
          ],
          if (_result != null && !_processingImage) ...[
            const SizedBox(height: 14),
            _buildQualityCard(l10n, _result!.qualityReport),
            const SizedBox(height: 14),
            _result!.isReliable
                ? _buildSupportedResultCard(l10n, _result!)
                : _buildUncertaintyFallbackCard(context, l10n, _result!),
          ],
          const SizedBox(height: 14),
          _buildLimitationNoticeCard(l10n),
        ],
      ),
    );
  }

  Widget _buildModelStatusBanner(AppLocalizations l10n) {
    if (_initializingModel) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.paleGreen,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.t('model_loading'),
                style: const TextStyle(color: AppTheme.forestGreen),
              ),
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
            Text(
              l10n.t('model_unavailable'),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.warningAmber,
              ),
            ),
            const SizedBox(height: 4),
            Text(_modelError!, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _initModel,
              child: Text(l10n.t('retry_load')),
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
              '${l10n.t('model_ready')} (${_classifier.activeModelName ?? "LiteRT"}, 24 classes)',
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

  Widget _buildCropSelectorCard(AppLocalizations l10n) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.t('select_crop_title'),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.t('select_crop_hint'),
              style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: CropType.values.map((crop) {
                final selected = crop == _selectedCrop;
                return ChoiceChip(
                  label: Text(l10n.cropName(crop)),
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

  Widget _buildCaptureCard(AppLocalizations l10n) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.t('capture_title'),
              style: const TextStyle(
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
              child: Text(
                l10n.t('capture_guide'),
                style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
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
                    label: Text(l10n.t('camera_btn')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _processingImage
                        ? null
                        : () => _handlePickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(l10n.t('gallery_btn')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewCard(AppLocalizations l10n) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    '${l10n.t('selected_image')} (${l10n.cropName(_selectedCrop)})',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
                TextButton.icon(
                  onPressed: _resetSelection,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(l10n.t('retake_btn')),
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

  Widget _buildQualityCard(AppLocalizations l10n, ImageQualityReport q) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.t('quality_title'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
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

  Widget _buildSupportedResultCard(AppLocalizations l10n, DiagnosisResult r) {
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
                Expanded(
                  child: Text(
                    '${l10n.cropName(r.selectedCrop)} — ${l10n.t('screening_result_title')}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: AppTheme.forestGreen,
                    ),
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
                'Next candidate in ${l10n.cropName(r.selectedCrop)}: ${r.secondWithinCrop!.diseaseDisplayName} (${(r.secondWithinCrop!.softmaxScore * 100).toStringAsFixed(1)}%)',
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
              child: Text(
                l10n.t('softmax_caution'),
                style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
              ),
            ),
            if (widget.onOpenGeneralCropGuide != null) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () =>
                    widget.onOpenGeneralCropGuide!(r.selectedCrop),
                icon: const Icon(Icons.menu_book_outlined),
                label: Text(l10n.t('open_crop_guide_btn')),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUncertaintyFallbackCard(
    BuildContext context,
    AppLocalizations l10n,
    DiagnosisResult r,
  ) {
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
            Row(
              children: [
                const Icon(Icons.help_outline, color: AppTheme.warningAmber),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.t('uncertain_title'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: AppTheme.warningAmber,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              l10n.langCode == 'en'
                  ? AppConstants.uncertaintyFallbackMessage
                  : l10n.t('uncertainty_fallback'),
              style: const TextStyle(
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
                label: Text(l10n.t('retake_other_btn')),
              ),
            ),
            if (widget.onOpenGeneralCropGuide != null) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () =>
                      widget.onOpenGeneralCropGuide!(r.selectedCrop),
                  icon: const Icon(Icons.menu_book_outlined),
                  label: Text(l10n.t('open_crop_guide_btn')),
                ),
              ),
            ],
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: () => _showExpertDialog(context, l10n),
                icon: const Icon(Icons.support_agent_outlined),
                label: Text(l10n.t('consult_expert_btn')),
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

  Widget _buildLimitationNoticeCard(AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.pureWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Text(
        l10n.t('field_limitation_notice'),
        style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
      ),
    );
  }
}
