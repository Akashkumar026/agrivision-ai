import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/agri_widgets.dart';
import '../../cost_estimator/data/cost_estimate_repository.dart';
import '../../cost_estimator/domain/cost_calculator.dart';
import '../../cost_estimator/domain/cost_models.dart';
import '../../diagnosis/data/screening_history_repository.dart';
import '../../diagnosis/domain/crop_type.dart';
import '../data/field_history_repository.dart';
import '../domain/field_record_models.dart';

enum RecordsFilter {
  all,
  screenings,
  costs,
}

/// Centralized Field-Wise History, Timeline, Side-by-Side Comparison & Cost Records UI.
/// Works 100% offline and preserves user records from online cache cleanup.
class MyRecordsScreen extends StatefulWidget {
  const MyRecordsScreen({
    super.key,
    required this.screenings,
    required this.costEstimates,
    required this.screeningRepository,
    required this.costRepository,
    required this.onRecordsChanged,
    this.fieldHistoryRepository,
  });

  final List<ScreeningHistoryRecord> screenings;
  final List<CostEstimateRecord> costEstimates;
  final ScreeningHistoryRepository screeningRepository;
  final CostEstimateRepository costRepository;
  final Future<void> Function() onRecordsChanged;
  final FieldHistoryRepository? fieldHistoryRepository;

  @override
  State<MyRecordsScreen> createState() => _MyRecordsScreenState();
}

class _MyRecordsScreenState extends State<MyRecordsScreen> {
  late final FieldHistoryRepository _fieldRepo;
  RecordsFilter _filter = RecordsFilter.all;

  List<FieldProfile> _fields = const [];
  List<FieldScreeningRecord> _fieldRecords = const [];
  String? _selectedFieldId; // null = All fields
  CropType? _cropFilter;
  FieldRecordStatusFilter _statusFilter = FieldRecordStatusFilter.all;
  FieldRecordDateFilter _dateFilter = FieldRecordDateFilter.all;
  final List<String> _compareIds = [];

  @override
  void initState() {
    super.initState();
    _fieldRepo = widget.fieldHistoryRepository ?? LocalFieldHistoryRepository();
    _loadFieldData();
  }

  @override
  void didUpdateWidget(covariant MyRecordsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.screenings.length != widget.screenings.length ||
        oldWidget.costEstimates.length != widget.costEstimates.length) {
      _loadFieldData();
    }
  }

  Future<void> _loadFieldData() async {
    try {
      final fields = await _fieldRepo.loadFields();
      final records = await _fieldRepo.loadRecords(
        fieldId: _selectedFieldId,
        crop: _cropFilter,
        dateFilter: _dateFilter,
        statusFilter: _statusFilter,
      );
      if (!mounted) return;
      setState(() {
        _fields = fields;
        _fieldRecords = records;
        _compareIds.removeWhere(
          (id) => !records.any((r) => r.recordId == id),
        );
      });
    } catch (_) {}
  }

  Future<void> _confirmDeleteFieldRecord(
    AppLocalizations l10n,
    FieldScreeningRecord rec,
  ) async {
    final ok = await _confirmDialog(
      l10n,
      body: l10n.t('delete_confirm_history_body'),
    );
    if (!ok) return;
    await _fieldRepo.deleteRecord(rec.recordId);
    await _loadFieldData();
    await widget.onRecordsChanged();
  }

  Future<void> _confirmDeleteScreening(
    AppLocalizations l10n,
    ScreeningHistoryRecord rec,
  ) async {
    final ok = await _confirmDialog(
      l10n,
      body: l10n.t('delete_confirm_history_body'),
    );
    if (!ok) return;
    await widget.screeningRepository.deleteById(rec.id);
    await widget.onRecordsChanged();
  }

  Future<void> _confirmDeleteCost(
    AppLocalizations l10n,
    CostEstimateRecord rec,
  ) async {
    final ok = await _confirmDialog(
      l10n,
      body: l10n.t('delete_confirm_cost_body'),
    );
    if (!ok) return;
    await widget.costRepository.deleteById(rec.id);
    await widget.onRecordsChanged();
  }

  Future<bool> _confirmDialog(
    AppLocalizations l10n, {
    required String body,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('delete_confirm_title')),
        content: Text(body),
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
    return confirmed == true;
  }

  void _toggleCompare(FieldScreeningRecord rec) {
    setState(() {
      if (_compareIds.contains(rec.recordId)) {
        _compareIds.remove(rec.recordId);
      } else {
        if (_compareIds.length >= 2) {
          _compareIds.removeAt(0);
        }
        _compareIds.add(rec.recordId);
      }
    });
  }

  void _showFieldRecordDetails(
    AppLocalizations l10n,
    FieldScreeningRecord rec,
  ) {
    final rawPct = (rec.confidence * 100).toStringAsFixed(1);
    final calPct = rec.calibratedConfidence != null
        ? '${(rec.calibratedConfidence! * 100).toStringAsFixed(1)}%'
        : 'N/A';
    final statusLabel = rec.isUncertain
        ? l10n.t('filter_status_uncertain')
        : l10n.t('filter_status_supported');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '${rec.fieldName} • ${l10n.cropName(rec.crop)}',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _thumbnailWidget(rec.imageRefPath, size: 120),
              const SizedBox(height: 8),
              Text(
                l10n.diseaseLabel(rec.predictedLabel),
                style: AppTypography.sectionTitle,
              ),
              const SizedBox(height: 6),
              Text('Status: $statusLabel'),
              Text('Raw Softmax: $rawPct% | Calibrated: $calPct'),
              Text(
                '${l10n.t('severity_title')}: ${l10n.t('severity_status_pending')}',
              ),
              Text('${l10n.t('model_version_label')}: ${rec.modelVersion}'),
              Text('Recorded: ${rec.createdAt.toLocal().toString().substring(0, 16)}'),
              if (rec.notes.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('${l10n.t('field_notes_label')}: ${rec.notes}'),
              ],
              const SizedBox(height: 8),
              AgriNoticeBox(
                text: l10n.t('rec_experimental_note'),
                isWarning: true,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.t('close_btn')),
          ),
        ],
      ),
    );
  }

  Widget _thumbnailWidget(String? path, {double size = 44}) {
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
          child: Image.file(
            file,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _placeholderThumb(size),
          ),
        );
      }
    }
    return _placeholderThumb(size);
  }

  Widget _placeholderThumb(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.paleGreen,
        borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
      ),
      child: const Icon(Icons.eco_outlined, color: AppTheme.forestGreen),
    );
  }

  void _showCostDetails(AppLocalizations l10n, CostEstimateRecord rec) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '${l10n.cropName(rec.crop)} — ${CostCalculator.formatInr(rec.totalCost)}',
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (rec.costPerAcre != null)
                Text(
                  '${l10n.t('cost_per_acre_label')}: ${CostCalculator.formatInr(rec.costPerAcre!)}',
                ),
              if (rec.costPerPlant != null)
                Text(
                  '${l10n.t('cost_per_plant_label')}: ${CostCalculator.formatInr(rec.costPerPlant!)}',
                ),
              const SizedBox(height: 8),
              ...rec.breakdown.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '• ${l10n.expenseCategoryName(item.category.id)}: ${CostCalculator.formatInr(item.totalAmount)}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.t('close_btn')),
          ),
        ],
      ),
    );
  }

  void _showScreeningDetails(
    AppLocalizations l10n,
    ScreeningHistoryRecord rec,
  ) {
    final scorePct = (rec.topSoftmaxScore * 100).toStringAsFixed(1);
    final marginPct = (rec.withinCropMargin * 100).toStringAsFixed(1);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '${l10n.cropName(rec.selectedCrop)} — ${l10n.diseaseLabel(rec.topWithinLabel)}',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${l10n.t('history_score_prefix')}: $scorePct% | Margin: $marginPct% | ${rec.inferenceMs} ms',
            ),
            const SizedBox(height: 8),
            Text(
              l10n.t('rec_experimental_note'),
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.warningAmber,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.t('softmax_caution'),
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.t('close_btn')),
          ),
        ],
      ),
    );
  }

  Widget _buildComparisonCard(AppLocalizations l10n) {
    if (_compareIds.length < 2) return const SizedBox.shrink();
    final a = _fieldRecords.where((r) => r.recordId == _compareIds[0]).firstOrNull;
    final b = _fieldRecords.where((r) => r.recordId == _compareIds[1]).firstOrNull;
    if (a == null || b == null) return const SizedBox.shrink();

    Widget col(FieldScreeningRecord rec) => Expanded(
          child: Container(
            padding: AppSpacing.noticePadding,
            decoration: BoxDecoration(
              color: AppTheme.softSurface,
              borderRadius: BorderRadius.circular(AppSpacing.inputRadius),
              border: Border.all(color: AppTheme.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(rec.fieldName, style: AppTypography.cardTitle),
                Text(
                  rec.createdAt.toLocal().toString().substring(0, 16),
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.diseaseLabel(rec.predictedLabel),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: AppTheme.forestGreen,
                  ),
                ),
                Text(
                  '${(rec.confidence * 100).toStringAsFixed(1)}% • ${rec.isUncertain ? l10n.t('filter_status_uncertain') : l10n.t('filter_status_supported')}',
                  style: AppTypography.caption,
                ),
              ],
            ),
          ),
        );

    return AgriSectionCard(
      title: l10n.t('field_compare_title'),
      icon: Icons.compare_arrows_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              col(a),
              const SizedBox(width: AppSpacing.sm),
              col(b),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          AgriNoticeBox(
            text: l10n.t('field_compare_disclaimer'),
            icon: Icons.info_outline,
            isWarning: true,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final showScreenings =
        _filter == RecordsFilter.all || _filter == RecordsFilter.screenings;
    final showCosts =
        _filter == RecordsFilter.all || _filter == RecordsFilter.costs;
    final combinedScreeningCount = _fieldRecords.isNotEmpty
        ? _fieldRecords.length
        : widget.screenings.length;
    final hasAny =
        (showScreenings && combinedScreeningCount > 0) ||
        (showCosts && widget.costEstimates.isNotEmpty);

    return SingleChildScrollView(
      padding: AppSpacing.pagePadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AgriHeroBanner(
            title: l10n.t('rec_title'),
            subtitle: l10n.t('rec_subtitle'),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              ChoiceChip(
                label: Text(
                  '${l10n.t('rec_filter_all')} (${combinedScreeningCount + widget.costEstimates.length})',
                ),
                selected: _filter == RecordsFilter.all,
                onSelected: (_) => setState(() => _filter = RecordsFilter.all),
              ),
              ChoiceChip(
                label: Text(
                  '${l10n.t('rec_filter_screenings')} ($combinedScreeningCount)',
                ),
                selected: _filter == RecordsFilter.screenings,
                onSelected: (_) =>
                    setState(() => _filter = RecordsFilter.screenings),
              ),
              ChoiceChip(
                label: Text(
                  '${l10n.t('rec_filter_costs')} (${widget.costEstimates.length})',
                ),
                selected: _filter == RecordsFilter.costs,
                onSelected: (_) => setState(() => _filter = RecordsFilter.costs),
              ),
            ],
          ),
          if (showScreenings) ...[
            const SizedBox(height: AppSpacing.md),
            AgriSectionCard(
              title: l10n.t('field_timeline_title'),
              icon: Icons.timeline_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String?>(
                    initialValue: _selectedFieldId,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(l10n.t('filter_all_fields')),
                      ),
                      ..._fields.map(
                        (f) => DropdownMenuItem<String?>(
                          value: f.fieldId,
                          child: Text(
                            '${f.fieldName} (${l10n.cropName(f.primaryCrop)})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (fid) {
                      setState(() => _selectedFieldId = fid);
                      _loadFieldData();
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<CropType?>(
                    initialValue: _cropFilter,
                    isExpanded: true,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: l10n.t('cost_select_crop'),
                    ),
                    items: [
                      DropdownMenuItem<CropType?>(
                        value: null,
                        child: Text(
                          l10n.t('rec_filter_all'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ...CropType.values.map(
                        (c) => DropdownMenuItem<CropType?>(
                          value: c,
                          child: Text(
                            l10n.cropName(c),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (c) {
                      setState(() => _cropFilter = c);
                      _loadFieldData();
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<FieldRecordStatusFilter>(
                          initialValue: _statusFilter,
                          isExpanded: true,
                          decoration: const InputDecoration(isDense: true),
                          items: [
                            DropdownMenuItem(
                              value: FieldRecordStatusFilter.all,
                              child: Text(
                                l10n.t('filter_status_all'),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DropdownMenuItem(
                              value: FieldRecordStatusFilter.supportedOnly,
                              child: Text(
                                l10n.t('filter_status_supported'),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DropdownMenuItem(
                              value: FieldRecordStatusFilter.uncertainOnly,
                              child: Text(
                                l10n.t('filter_status_uncertain'),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                          onChanged: (s) {
                            if (s != null) {
                              setState(() => _statusFilter = s);
                              _loadFieldData();
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<FieldRecordDateFilter>(
                          initialValue: _dateFilter,
                          isExpanded: true,
                          decoration: const InputDecoration(isDense: true),
                          items: const [
                            DropdownMenuItem(
                              value: FieldRecordDateFilter.all,
                              child: Text('All Dates', overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem(
                              value: FieldRecordDateFilter.last7Days,
                              child: Text('7d', overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem(
                              value: FieldRecordDateFilter.last30Days,
                              child: Text('30d', overflow: TextOverflow.ellipsis),
                            ),
                          ],
                          onChanged: (d) {
                            if (d != null) {
                              setState(() => _dateFilter = d);
                              _loadFieldData();
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  if (_fieldRecords.length >= 2) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      l10n.t('field_compare_select_hint'),
                      style: AppTypography.caption,
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (!hasAny) AgriEmptyState(message: l10n.t('rec_empty_all')),
          if (showScreenings && _compareIds.length == 2) ...[
            _buildComparisonCard(l10n),
            const SizedBox(height: AppSpacing.md),
          ],
          if (showScreenings && _fieldRecords.isNotEmpty) ...[
            ..._fieldRecords.map((rec) {
              final dateStr = rec.createdAt.toLocal().toString().substring(0, 16);
              final label = rec.isUncertain
                  ? l10n.t('history_uncertain_tag')
                  : l10n.diseaseLabel(rec.predictedLabel);
              final isChecked = _compareIds.contains(rec.recordId);
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: ListTile(
                    onTap: () => _showFieldRecordDetails(l10n, rec),
                    leading: _thumbnailWidget(rec.imageRefPath),
                    title: Text(
                      '${l10n.cropName(rec.crop)}: $label',
                      style: AppTypography.cardTitle,
                    ),
                    subtitle: Text(
                      '${rec.fieldName} • $dateStr • ${(rec.confidence * 100).toStringAsFixed(1)}%',
                      style: AppTypography.caption,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: isChecked,
                          onChanged: (_) => _toggleCompare(rec),
                        ),
                        IconButton(
                          tooltip: l10n.t('cost_delete_btn'),
                          icon: const Icon(
                            Icons.delete_outline,
                            color: AppTheme.warningAmber,
                          ),
                          onPressed: () => _confirmDeleteFieldRecord(l10n, rec),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(height: 10),
          ] else if (showScreenings && widget.screenings.isNotEmpty) ...[
            Text(
              l10n.t('rec_filter_screenings'),
              style: AppTypography.sectionTitle,
            ),
            const SizedBox(height: 6),
            ...widget.screenings.map((rec) {
              final dateStr = rec.createdAt.toLocal().toString().substring(0, 16);
              final label = rec.isReliable
                  ? l10n.diseaseLabel(rec.topWithinLabel)
                  : l10n.t('history_uncertain_tag');
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  onTap: () => _showScreeningDetails(l10n, rec),
                  leading: Icon(
                    rec.isReliable ? Icons.eco : Icons.help_outline,
                    color: rec.isReliable
                        ? AppTheme.forestGreen
                        : AppTheme.warningAmber,
                  ),
                  title: Text(
                    '${l10n.cropName(rec.selectedCrop)}: $label',
                    style: AppTypography.cardTitle,
                  ),
                  subtitle: Text(
                    '$dateStr • ${l10n.t('rec_experimental_note')}',
                    style: AppTypography.caption,
                  ),
                  trailing: IconButton(
                    tooltip: l10n.t('cost_delete_btn'),
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppTheme.warningAmber,
                    ),
                    onPressed: () => _confirmDeleteScreening(l10n, rec),
                  ),
                ),
              );
            }),
            const SizedBox(height: 10),
          ],
          if (showCosts && widget.costEstimates.isNotEmpty) ...[
            Text(
              l10n.t('rec_filter_costs'),
              style: AppTypography.sectionTitle,
            ),
            const SizedBox(height: 6),
            ...widget.costEstimates.map((rec) {
              final dateStr = rec.createdAt.toLocal().toString().substring(0, 16);
              final modeText = rec.mode == EstimationMode.perAcre
                  ? '${l10n.t('cost_mode_per_acre')} (${rec.quantity.toStringAsFixed(2)})'
                  : '${l10n.t('cost_mode_per_plant')} (${rec.quantity.toStringAsFixed(0)})';
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  onTap: () => _showCostDetails(l10n, rec),
                  leading: const Icon(
                    Icons.calculate_outlined,
                    color: AppTheme.forestGreen,
                  ),
                  title: Text(
                    '${l10n.cropName(rec.crop)} — ${CostCalculator.formatInr(rec.totalCost)}',
                    style: AppTypography.cardTitle,
                  ),
                  subtitle: Text(
                    '$modeText • $dateStr',
                    style: AppTypography.caption,
                  ),
                  trailing: IconButton(
                    tooltip: l10n.t('cost_delete_btn'),
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppTheme.warningAmber,
                    ),
                    onPressed: () => _confirmDeleteCost(l10n, rec),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
