import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/agri_widgets.dart';
import '../../home/presentation/home_screen.dart';
import '../../records/data/field_history_repository.dart';
import '../../records/domain/field_record_models.dart';
import '../data/disease_classifier.dart';
import '../data/image_preprocessor.dart';
import '../data/screening_history_repository.dart';
import '../domain/crop_type.dart';
import '../domain/prediction_result.dart';
import 'widgets/field_collection_card.dart';
import 'widgets/gradcam_heatmap_card.dart';
import 'widgets/severity_pending_card.dart';

typedef ImageBytesPicker = Future<Uint8List?> Function(ImageSource source);
typedef CameraPermissionRequester = Future<bool> Function();
typedef GalleryPermissionRequester = Future<bool> Function();
typedef _LocalizedErrorBuilder = String Function(AppLocalizations l10n);

/// Main offline screening screen for AgriVision AI (Step 4 & Step 5 safe link).
class DiagnosisScreen extends StatefulWidget {
  const DiagnosisScreen({
    super.key,
    this.classifier,
    this.historyRepository,
    this.fieldHistoryRepository,
    this.imageBytesPicker,
    this.cameraPermissionRequester,
    this.galleryPermissionRequester,
    this.selectedCrop = CropType.tomato,
    this.onCropChanged,
    this.onOpenGeneralCropGuide,
    this.onOpenMyRecords,
    this.onRecordsChanged,
    this.onModelStatusChanged,
  });

  final DiseaseClassifier? classifier;
  final ScreeningHistoryRepository? historyRepository;
  final FieldHistoryRepository? fieldHistoryRepository;
  final ImageBytesPicker? imageBytesPicker;
  final CameraPermissionRequester? cameraPermissionRequester;
  final GalleryPermissionRequester? galleryPermissionRequester;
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
  late final FieldHistoryRepository _fieldHistoryRepository;
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _notesCtrl = TextEditingController();

  late CropType _selectedCrop;
  bool _initializingModel = true;
  String? _modelError;

  bool _processingImage = false;
  Uint8List? _selectedImageBytes;
  String? _selectedImagePath;
  DiagnosisResult? _result;
  _LocalizedErrorBuilder? _imageErrorBuilder;
  List<ScreeningHistoryRecord> _history = const [];
  List<FieldProfile> _fields = const [];
  FieldProfile? _selectedField;
  bool _savedToField = false;

  @override
  void initState() {
    super.initState();
    _selectedCrop = widget.selectedCrop;
    _ownsClassifier = widget.classifier == null;
    _classifier = widget.classifier ?? LiteRtDiseaseClassifier();
    _historyRepository =
        widget.historyRepository ?? LocalScreeningHistoryRepository();
    _fieldHistoryRepository =
        widget.fieldHistoryRepository ?? LocalFieldHistoryRepository();
    _initModel();
    _loadHistory();
    _loadFields();
  }

  Future<void> _loadFields() async {
    try {
      final loaded = await _fieldHistoryRepository.loadFields();
      if (!mounted || loaded.isEmpty) return;
      setState(() {
        _fields = loaded;
        _selectedField ??= loaded.first;
      });
    } catch (_) {}
  }

  Future<void> _showCreateFieldDialog(AppLocalizations l10n) async {
    final nameCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var dialogCrop = _selectedCrop;
    final created = await showDialog<FieldProfile>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(l10n.t('field_create_btn')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.t('field_name_label'),
                    hintText: l10n.t('field_name_hint'),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<CropType>(
                  initialValue: dialogCrop,
                  items: CropType.values
                      .map(
                        (c) => DropdownMenuItem(
                          value: c,
                          child: Text(l10n.cropName(c)),
                        ),
                      )
                      .toList(),
                  onChanged: (c) {
                    if (c != null) setDialogState(() => dialogCrop = c);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.t('field_notes_label'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.t('cancel_btn')),
            ),
            ElevatedButton(
              onPressed: () {
                final cleanName = nameCtrl.text.trim();
                if (cleanName.isEmpty) return;
                final now = DateTime.now();
                Navigator.of(ctx).pop(
                  FieldProfile(
                    fieldId: 'fld_${now.microsecondsSinceEpoch}',
                    fieldName: cleanName,
                    primaryCrop: dialogCrop,
                    createdAt: now,
                    notes: notesCtrl.text.trim(),
                  ),
                );
              },
              child: Text(l10n.t('save_btn')),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    notesCtrl.dispose();
    if (created == null) return;
    await _fieldHistoryRepository.saveField(created);
    await _loadFields();
    if (!mounted) return;
    setState(() {
      _selectedField = created;
      _selectedCrop = created.primaryCrop;
    });
    widget.onCropChanged?.call(created.primaryCrop);
  }

  Future<void> _saveCurrentToFieldHistory(
    AppLocalizations l10n,
    DiagnosisResult result,
  ) async {
    final activeField = _selectedField ??
        FieldProfile(
          fieldId: LocalFieldHistoryRepository.defaultLegacyFieldId,
          fieldName: l10n.t('field_default_name'),
          primaryCrop: _selectedCrop,
          createdAt: DateTime(2026, 1, 1),
        );
    final rec = FieldScreeningRecord.fromDiagnosis(
      field: activeField,
      result: result,
      imageRefPath: _selectedImagePath,
      notes: _notesCtrl.text.trim(),
    );
    await _fieldHistoryRepository.saveRecord(rec);
    await widget.onRecordsChanged?.call();
    if (!mounted) return;
    setState(() => _savedToField = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.t('saved_to_field_toast'))),
    );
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
      await _recoverLostImage();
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
    _notesCtrl.dispose();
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

  /// Requests Android media/storage permission when needed for OEM galleries,
  /// while still allowing Android's system Photo Picker when available.
  Future<bool> _requestGalleryPermission() async {
    if (widget.galleryPermissionRequester != null) {
      final allowed = await widget.galleryPermissionRequester!();
      if (!allowed && mounted) {
        setState(() {
          _imageErrorBuilder = (l10n) => l10n.t('gal_perm_denied');
        });
      }
      return allowed;
    }
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      final photosStatus = await Permission.photos.request();
      if (photosStatus.isGranted || photosStatus.isLimited) {
        return true;
      }
      final storageStatus = await Permission.storage.request();
      if (storageStatus.isGranted || storageStatus.isLimited) {
        return true;
      }
    } catch (_) {
      // Fall through so Android Photo Picker / SAF GET_CONTENT can still run.
    }
    // Modern Android Photo Picker & SAF grant temporary URI access without
    // broad media permissions; allow pickImage to proceed and report only if
    // the platform actually denies access.
    return true;
  }

  Future<void> _recoverLostImage() async {
    if (kIsWeb || widget.imageBytesPicker != null) return;
    if (!Platform.isAndroid) return;
    try {
      final LostDataResponse response = await _picker.retrieveLostData();
      if (response.isEmpty || response.file == null) return;
      final bytes = await _readXFileBytes(response.file!);
      if (bytes == null || bytes.isEmpty || !mounted || !_classifier.isReady) {
        return;
      }
      final result = await _classifier.classifyImageBytes(
        bytes,
        selectedCrop: _selectedCrop,
      );
      if (!mounted) return;
      setState(() {
        _selectedImageBytes = bytes;
        _selectedImagePath = response.file!.path;
        _result = result;
        _savedToField = false;
      });
      await _recordScreening(result);
    } catch (_) {
      // Ignore recoverable lost-data errors safely.
    }
  }

  Future<Uint8List?> _readXFileBytes(XFile xfile) async {
    var bytes = await xfile.readAsBytes();
    if (bytes.isEmpty && xfile.path.isNotEmpty) {
      final file = File(xfile.path);
      if (await file.exists()) {
        bytes = await file.readAsBytes();
      }
    }
    return bytes;
  }

  Future<(Uint8List, String?)?> _pickImageData(ImageSource source) async {
    if (widget.imageBytesPicker != null) {
      final b = await widget.imageBytesPicker!(source);
      if (b == null) return null;
      return (b, null);
    }
    XFile? xfile;
    try {
      xfile = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 95,
      );
    } on PlatformException {
      // Retry without native bitmap resizer in case OEM gallery URI/format
      // fails inside ImageResizer; ImagePreprocessor resizes safely in Dart.
      xfile = await _picker.pickImage(source: source);
    }
    if (xfile == null) return null;
    final bytes = await _readXFileBytes(xfile);
    if (bytes == null || bytes.isEmpty) {
      throw InvalidImageException(
        'Selected image file is empty or unreadable.',
        reason: InvalidImageReason.empty,
      );
    }
    return (bytes, xfile.path);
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
    } else if (source == ImageSource.gallery) {
      final granted = await _requestGalleryPermission();
      if (!granted) return;
    }

    setState(() => _processingImage = true);
    try {
      final picked = await _pickImageData(source);
      if (picked == null) {
        if (!mounted) return;
        setState(() => _processingImage = false);
        return;
      }
      final bytes = picked.$1;
      final imgPath = picked.$2;
      final result = await _classifier.classifyImageBytes(
        bytes,
        selectedCrop: _selectedCrop,
      );
      if (!mounted) return;
      setState(() {
        _selectedImageBytes = bytes;
        _selectedImagePath = imgPath;
        _result = result;
        _savedToField = false;
        _processingImage = false;
      });
      await _recordScreening(result);
    } on PlatformException catch (e) {
      if (!mounted) return;
      final code = e.code.toLowerCase();
      final isPerm = code.contains('photo_access_denied') ||
          code.contains('camera_access_denied') ||
          code.contains('permission');
      setState(() {
        _result = null;
        _savedToField = false;
        _imageErrorBuilder = (l10n) => isPerm
            ? (source == ImageSource.camera
                ? l10n.t('cam_perm_denied')
                : l10n.t('gal_perm_denied'))
            : '${l10n.t('analyze_failed')}: ${e.message ?? e.code}';
        _processingImage = false;
      });
    } on InvalidImageException catch (e) {
      if (!mounted) return;
      setState(() {
        _selectedImageBytes = null;
        _selectedImagePath = null;
        _result = null;
        _savedToField = false;
        _imageErrorBuilder = (l10n) => l10n.invalidImageError(e);
        _processingImage = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _result = null;
        _savedToField = false;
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
      _selectedImagePath = null;
      _result = null;
      _imageErrorBuilder = null;
      _savedToField = false;
      _notesCtrl.clear();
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
      padding: AppSpacing.pagePadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildModelStatusBanner(l10n),
          const SizedBox(height: AppSpacing.md),
          _buildFieldSelectorCard(l10n),
          const SizedBox(height: AppSpacing.md),
          _buildCropSelectorCard(l10n),
          const SizedBox(height: AppSpacing.md),
          _buildCaptureCard(l10n),
          if (_imageErrorBuilder != null) ...[
            const SizedBox(height: AppSpacing.md),
            _buildErrorCard(_imageErrorBuilder!(l10n)),
          ],
          if (_processingImage) ...[
            const SizedBox(height: AppSpacing.lg),
            const Center(child: CircularProgressIndicator()),
          ],
          if (_selectedImageBytes != null && !_processingImage) ...[
            const SizedBox(height: AppSpacing.md),
            _buildPreviewCard(l10n),
          ],
          if (_result != null && !_processingImage) ...[
            const SizedBox(height: AppSpacing.md),
            _buildQualityCard(l10n, _result!.qualityReport),
            const SizedBox(height: AppSpacing.md),
            _result!.isReliable
                ? _buildSupportedResultCard(l10n, _result!)
                : _buildUncertaintyFallbackCard(context, l10n, _result!),
            if (_selectedImageBytes != null &&
                _result!.gradCamExplanation != null) ...[
              const SizedBox(height: AppSpacing.md),
              GradCamHeatmapCard(
                originalImageBytes: _selectedImageBytes!,
                explanation: _result!.gradCamExplanation!,
                l10n: l10n,
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            SeverityPendingCard(
              severity: _result!.severityEstimate,
              l10n: l10n,
            ),
            const SizedBox(height: AppSpacing.md),
            _buildSaveToFieldCard(l10n, _result!),
          ],
          const SizedBox(height: AppSpacing.md),
          FieldCollectionCard(
            selectedCrop: _selectedCrop,
            hasImageSelected: _selectedImageBytes != null,
            suggestedCondition: _result != null
                ? _result!.topWithinCrop.diseaseDisplayName
                : '',
          ),
          const SizedBox(height: AppSpacing.md),
          _buildHistoryCard(context, l10n),
          const SizedBox(height: AppSpacing.md),
          _buildLimitationNoticeCard(l10n),
        ],
      ),
    );
  }

  Widget _buildFieldSelectorCard(AppLocalizations l10n) {
    final fields = _fields;
    final activeId = _selectedField?.fieldId ??
        (fields.isNotEmpty ? fields.first.fieldId : null);

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            const Icon(Icons.landscape_outlined, color: AppTheme.forestGreen, size: 18),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: fields.isEmpty
                  ? Text(
                      l10n.t('field_default_name'),
                      style: AppTypography.bodyMuted,
                    )
                  : DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: activeId,
                        isExpanded: true,
                        isDense: true,
                        items: fields
                            .map(
                              (f) => DropdownMenuItem(
                                value: f.fieldId,
                                child: Text(
                                  '${f.fieldName} (${l10n.cropName(f.primaryCrop)})',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (fid) {
                          if (fid == null) return;
                          final picked =
                              fields.firstWhere((f) => f.fieldId == fid);
                          setState(() => _selectedField = picked);
                          if (picked.primaryCrop != _selectedCrop) {
                            _reanalyzeForCrop(picked.primaryCrop);
                          }
                        },
                      ),
                    ),
            ),
            TextButton(
              onPressed: () => _showCreateFieldDialog(l10n),
              child: Text(l10n.t('field_create_btn')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSaveToFieldCard(AppLocalizations l10n, DiagnosisResult r) {
    final activeFieldName =
        _selectedField?.fieldName ?? l10n.t('field_default_name');
    return AgriSectionCard(
      title: l10n.t('save_to_field_btn'),
      icon: Icons.bookmark_add_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${l10n.t('field_name_label')}: $activeFieldName (${l10n.cropName(r.selectedCrop)})',
            style: AppTypography.bodyMuted,
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _notesCtrl,
            decoration: InputDecoration(
              isDense: true,
              labelText: l10n.t('field_notes_label'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AgriPrimaryButton(
            label: _savedToField
                ? l10n.t('saved_to_field_toast')
                : l10n.t('save_to_field_btn'),
            icon: _savedToField ? Icons.check_circle_outline : Icons.save_outlined,
            onPressed: _savedToField
                ? null
                : () => _saveCurrentToFieldHistory(l10n, r),
          ),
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
              child: Container(
                color: AppTheme.softSurface,
                height: 220,
                width: double.infinity,
                child: Image.memory(
                  _selectedImageBytes!,
                  fit: BoxFit.contain,
                ),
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: r.isHealthyPrediction
                    ? AppTheme.paleGreen
                    : AppTheme.mutedGoldBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: r.isHealthyPrediction
                      ? AppTheme.forestGreen.withValues(alpha: 0.4)
                      : AppTheme.mutedGold.withValues(alpha: 0.6),
                ),
              ),
              child: Text(
                r.isHealthyPrediction
                    ? l10n.t('healthy_status_badge')
                    : l10n.t('diseased_status_badge'),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: r.isHealthyPrediction
                      ? AppTheme.forestGreen
                      : AppTheme.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 8),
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
            if (r.calibratedConfidence != null) ...[
              const SizedBox(height: 3),
              Text(
                l10n.calibratedScoreSummary(r),
                style: const TextStyle(fontSize: 12, color: AppTheme.forestGreen),
              ),
            ],
            if (r.secondWithinCrop != null) ...[
              const SizedBox(height: 4),
              Text(
                l10n.nextCandidateSummary(r.selectedCrop, r.secondWithinCrop!),
                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),
            ],
            const SizedBox(height: 10),
            if (r.hasExternalCropBackgroundSignal) ...[
              AgriNoticeBox(
                text: l10n.tArgs('soil_bg_caution', {
                  'crop': l10n.cropName(r.selectedCrop),
                }),
                icon: Icons.warning_amber_rounded,
                isWarning: true,
              ),
              const SizedBox(height: 8),
            ],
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
