import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../data/disease_classifier.dart';
import '../data/image_preprocessor.dart';
import '../data/screening_history_repository.dart';
import '../domain/crop_type.dart';
import '../domain/prediction_result.dart';
import '../../home/presentation/home_screen.dart';

typedef ImageBytesPicker = Future<Uint8List?> Function(ImageSource source);
typedef CameraPermissionRequester = Future<bool> Function();
typedef _LocalizedErrorBuilder = String Function(AppLocalizations l10n);

/// Main offline screening screen for AgriVision AI (Step 4 & Step 5 safe link).
class DiagnosisScreen extends StatefulWidget {
  const DiagnosisScreen({
    super.key,
    this.classifier,
    this.historyRepository,
    this.imageBytesPicker,
    this.cameraPermissionRequester,
    this.selectedCrop = CropType.tomato,
    this.onCropChanged,
    this.onOpenGeneralCropGuide,
    this.onOpenMyRecords,
    this.onRecordsChanged,
    this.onModelStatusChanged,
  });

  final DiseaseClassifier? classifier;
  final ScreeningHistoryRepository? historyRepository;
  final ImageBytesPicker? imageBytesPicker;
  final CameraPermissionRequester? cameraPermissionRequester;
  final CropType selectedCrop;
  final ValueChanged<CropType>? onCropChanged;
  final ValueChanged<CropType>? onOpenGeneralCropGuide;
  final VoidCallback? onOpenMyRecords;
  final Future<void> Function()? onRecordsChanged;
  final ValueChanged<ModelHealthState>? onModelStatusChanged;

  @override
  State<DiagnosisScreen> createState() => _DiagnosisScreenState();
}

class _DiagnosisScreenState extends State<DiagnosisScreen> {
  late final DiseaseClassifier _classifier;
  late final bool _ownsClassifier;
  late final ScreeningHistoryRepository _historyRepository;
  final ImagePicker _picker = ImagePicker();

  late CropType _selectedCrop;
  bool _initializingModel = true;
  String? _modelError;

  bool _processingImage = false;
  Uint8List? _selectedImageBytes;
  DiagnosisResult? _result;
  _LocalizedErrorBuilder? _imageErrorBuilder;
  List<ScreeningHistoryRecord> _history = const [];

  @override
  void initState() {
    super.initState();
    _selectedCrop = widget.selectedCrop;
    _ownsClassifier = widget.classifier == null;
    _classifier = widget.classifier ?? LiteRtDiseaseClassifier();
    _historyRepository =
        widget.historyRepository ?? LocalScreeningHistoryRepository();
    _initModel();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final loaded = await _historyRepository.loadAll();
      if (!mounted) return;
      setState(() => _history = loaded);
    } catch (_) {
      // Keep UI functional even if local history read fails.
    }
  }

  Future<void> _recordScreening(DiagnosisResult result) async {
    try {
      await _historyRepository.save(ScreeningHistoryRecord.fromDiagnosis(result));
      final loaded = await _historyRepository.loadAll();
      if (!mounted) return;
      setState(() => _history = loaded);
      await widget.onRecordsChanged?.call();
    } catch (_) {
      // Ignore persistence failures without blocking screening results.
    }
  }

  Future<void> _confirmAndDeleteHistory(
    BuildContext context,
    AppLocalizations l10n,
    ScreeningHistoryRecord rec,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('delete_confirm_title')),
        content: Text(l10n.t('delete_confirm_history_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.t('cancel_btn')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              l10n.t('cost_delete_btn'),
              style: const TextStyle(color: AppTheme.warningAmber),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _historyRepository.deleteById(rec.id);
    await _loadHistory();
    await widget.onRecordsChanged?.call();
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
      widget.onModelStatusChanged?.call(ModelHealthState.ready);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializingModel = false;
        _modelError = e.toString();
      });
      widget.onModelStatusChanged?.call(ModelHealthState.unavailable);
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
        _imageErrorBuilder = (l10n) => l10n.t('cam_perm_permanent');
      });
      await openAppSettings();
    } else if (mounted) {
      setState(() {
        _imageErrorBuilder = (l10n) => l10n.t('cam_perm_denied');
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
        _imageErrorBuilder =
            (l10n) => _modelError ?? l10n.t('model_still_loading');
      });
      return;
    }

    setState(() {
      _imageErrorBuilder = null;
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
      await _recordScreening(result);
    } on InvalidImageException catch (e) {
      if (!mounted) return;
      setState(() {
        _selectedImageBytes = null;
        _result = null;
        _imageErrorBuilder = (l10n) => l10n.invalidImageError(e);
        _processingImage = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _result = null;
        _imageErrorBuilder = (l10n) => '${l10n.t('analyze_failed')}: $e';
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
      await _recordScreening(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _imageErrorBuilder = (l10n) => '${l10n.t('reeval_failed')}: $e';
        _processingImage = false;
      });
    }
  }

  void _resetSelection() {
    setState(() {
      _selectedImageBytes = null;
      _result = null;
      _imageErrorBuilder = null;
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
          if (_imageErrorBuilder != null) ...[
            const SizedBox(height: 14),
            _buildErrorCard(_imageErrorBuilder!(l10n)),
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
          _buildHistoryCard(context, l10n),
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
              '${l10n.t('model_ready')} (${_classifier.activeModelName ?? "LiteRT"}, 24 ${l10n.t('classes_unit')})',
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
                _metricChip('${l10n.t('metric_resolution')}: ${q.width}x${q.height}'),
                _metricChip('${l10n.t('metric_sharpness')}: ${q.blurVariance.toStringAsFixed(0)}'),
                _metricChip('${l10n.t('metric_brightness')}: ${q.meanBrightness.toStringAsFixed(0)}'),
                _metricChip('${l10n.t('metric_leaf_area')}: ${(q.foliageRatio * 100).toStringAsFixed(0)}%'),
              ],
            ),
            if (!q.isAcceptable) ...[
              const SizedBox(height: 8),
              ...(q.structuredIssues.isNotEmpty
                      ? q.structuredIssues.map(l10n.qualityIssueText)
                      : q.issues)
                  .map(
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
              l10n.diseaseLabel(r.topWithinCrop.rawLabel),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.modelScoreSummary(r),
              style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
            ),
            if (r.secondWithinCrop != null) ...[
              const SizedBox(height: 4),
              Text(
                l10n.nextCandidateSummary(r.selectedCrop, r.secondWithinCrop!),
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
            if (widget.onOpenMyRecords != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.bookmark_added_outlined,
                      size: 16, color: AppTheme.forestGreen),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      l10n.t('diag_saved_badge'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.forestGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.onOpenMyRecords,
                    child: Text(l10n.t('diag_view_records_btn')),
                  ),
                ],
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
            ...(r.structuredReasons.isNotEmpty
                    ? r.structuredReasons.map(l10n.uncertaintyReasonText)
                    : r.uncertaintyReasons)
                .map(
              (reason) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('• $reason', style: const TextStyle(fontSize: 12.5)),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.latencySummary(r),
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
            if (widget.onOpenMyRecords != null) ...[
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: widget.onOpenMyRecords,
                  icon: const Icon(Icons.folder_copy_outlined),
                  label: Text(l10n.t('diag_view_records_btn')),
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

  Widget _buildHistoryCard(BuildContext context, AppLocalizations l10n) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.history, color: AppTheme.forestGreen, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.t('history_header'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_history.isEmpty)
              Text(
                l10n.t('history_empty'),
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.textSecondary,
                ),
              )
            else
              ..._history.take(5).map((rec) {
                final dateStr =
                    '${rec.createdAt.year}-${rec.createdAt.month.toString().padLeft(2, '0')}-${rec.createdAt.day.toString().padLeft(2, '0')} '
                    '${rec.createdAt.hour.toString().padLeft(2, '0')}:${rec.createdAt.minute.toString().padLeft(2, '0')}';
                final scorePct =
                    (rec.topSoftmaxScore * 100).toStringAsFixed(1);
                final statusTag = rec.isReliable
                    ? l10n.t('history_reliable_tag')
                    : l10n.t('history_uncertain_tag');
                final summaryTitle = rec.isReliable
                    ? '${l10n.cropName(rec.selectedCrop)}: ${l10n.diseaseLabel(rec.topWithinLabel)}'
                    : '${l10n.cropName(rec.selectedCrop)}: $statusTag';
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.softSurface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderSubtle),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          rec.isReliable
                              ? Icons.check_circle_outline
                              : Icons.help_outline,
                          size: 18,
                          color: rec.isReliable
                              ? AppTheme.forestGreen
                              : AppTheme.warningAmber,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                summaryTitle,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$dateStr  |  ${l10n.t('history_score_prefix')}: $scorePct%  |  ${rec.inferenceMs} ms',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.t('cost_delete_btn'),
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: AppTheme.warningAmber,
                          ),
                          onPressed: () =>
                              _confirmAndDeleteHistory(context, l10n, rec),
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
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
