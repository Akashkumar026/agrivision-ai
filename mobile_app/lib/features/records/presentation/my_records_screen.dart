import 'package:flutter/material.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../cost_estimator/data/cost_estimate_repository.dart';
import '../../cost_estimator/domain/cost_calculator.dart';
import '../../cost_estimator/domain/cost_models.dart';
import '../../diagnosis/data/screening_history_repository.dart';

enum RecordsFilter {
  all,
  screenings,
  costs,
}

/// Centralized My Records workspace unifying saved offline leaf screenings
/// and cost estimates, isolated from online cache eviction.
class MyRecordsScreen extends StatefulWidget {
  const MyRecordsScreen({
    super.key,
    required this.screenings,
    required this.costEstimates,
    required this.screeningRepository,
    required this.costRepository,
    required this.onRecordsChanged,
  });

  final List<ScreeningHistoryRecord> screenings;
  final List<CostEstimateRecord> costEstimates;
  final ScreeningHistoryRepository screeningRepository;
  final CostEstimateRepository costRepository;
  final Future<void> Function() onRecordsChanged;

  @override
  State<MyRecordsScreen> createState() => _MyRecordsScreenState();
}

class _MyRecordsScreenState extends State<MyRecordsScreen> {
  RecordsFilter _filter = RecordsFilter.all;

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

  void _showCostDetails(AppLocalizations l10n, CostEstimateRecord rec) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${l10n.cropName(rec.crop)} — ${CostCalculator.formatInr(rec.totalCost)}'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (rec.costPerAcre != null)
                Text('${l10n.t('cost_per_acre_label')}: ${CostCalculator.formatInr(rec.costPerAcre!)}'),
              if (rec.costPerPlant != null)
                Text('${l10n.t('cost_per_plant_label')}: ${CostCalculator.formatInr(rec.costPerPlant!)}'),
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final showScreenings = _filter == RecordsFilter.all ||
        _filter == RecordsFilter.screenings;
    final showCosts =
        _filter == RecordsFilter.all || _filter == RecordsFilter.costs;
    final hasAny =
        (showScreenings && widget.screenings.isNotEmpty) ||
        (showCosts && widget.costEstimates.isNotEmpty);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.paleGreen,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.t('rec_title'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.forestGreen,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.t('rec_subtitle'),
                  style: const TextStyle(fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: Text('${l10n.t('rec_filter_all')} (${widget.screenings.length + widget.costEstimates.length})'),
                selected: _filter == RecordsFilter.all,
                onSelected: (_) => setState(() => _filter = RecordsFilter.all),
              ),
              ChoiceChip(
                label: Text('${l10n.t('rec_filter_screenings')} (${widget.screenings.length})'),
                selected: _filter == RecordsFilter.screenings,
                onSelected: (_) =>
                    setState(() => _filter = RecordsFilter.screenings),
              ),
              ChoiceChip(
                label: Text('${l10n.t('rec_filter_costs')} (${widget.costEstimates.length})'),
                selected: _filter == RecordsFilter.costs,
                onSelected: (_) => setState(() => _filter = RecordsFilter.costs),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!hasAny)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  l10n.t('rec_empty_all'),
                  style: const TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            ),
          if (showScreenings && widget.screenings.isNotEmpty) ...[
            Text(
              l10n.t('rec_filter_screenings'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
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
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    '$dateStr • ${l10n.t('rec_experimental_note')}',
                    style: const TextStyle(fontSize: 11.5),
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
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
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
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    '$modeText • $dateStr',
                    style: const TextStyle(fontSize: 12),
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
