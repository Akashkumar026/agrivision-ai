import 'package:flutter/material.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../diagnosis/domain/crop_type.dart';
import '../../market/data/market_price_repository.dart';
import '../../market/domain/market_models.dart';
import '../data/cost_estimate_repository.dart';
import '../domain/cost_calculator.dart';
import '../domain/cost_models.dart';

/// Offline Smart Agricultural Cost Estimation screen with optional separated market references.
class CostEstimatorScreen extends StatefulWidget {
  const CostEstimatorScreen({
    super.key,
    required this.selectedCrop,
    required this.onCropChanged,
    this.repository,
    this.marketRepository,
    this.onRecordsChanged,
  });

  final CropType selectedCrop;
  final ValueChanged<CropType> onCropChanged;
  final CostEstimateRepository? repository;
  final MarketPriceRepository? marketRepository;
  final Future<void> Function()? onRecordsChanged;

  @override
  State<CostEstimatorScreen> createState() => _CostEstimatorScreenState();
}

class _CostEstimatorScreenState extends State<CostEstimatorScreen> {
  late final CostEstimateRepository _repo;
  EstimationMode _mode = EstimationMode.perAcre;
  final TextEditingController _quantityController = TextEditingController();
  final Map<ExpenseCategory, TextEditingController> _expenseControllers = {
    for (final cat in ExpenseCategory.values) cat: TextEditingController(),
  };

  String? _validationErrorKey;
  CostEstimateRecord? _currentResult;
  List<CostEstimateRecord> _saved = const [];
  final Set<String> _compareIds = {};
  CostComparisonResult? _comparison;
  bool _saving = false;
  MarketPriceResult? _marketResult;
  bool _loadingMarket = false;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? LocalCostEstimateRepository();
    _loadSaved();
  }

  @override
  void dispose() {
    _quantityController.dispose();
    for (final c in _expenseControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final loaded = await _repo.loadAll();
    if (!mounted) return;
    setState(() => _saved = loaded);
  }

  List<ExpenseCategory> get _activeCategories => _mode == EstimationMode.perAcre
      ? ExpenseCategory.perAcreCategories
      : ExpenseCategory.perPlantCategories;

  void _calculate() {
    final rawMap = <ExpenseCategory, String>{
      for (final cat in _activeCategories)
        cat: _expenseControllers[cat]!.text,
    };
    try {
      final result = CostCalculator.calculate(
        crop: widget.selectedCrop,
        mode: _mode,
        quantityInput: _quantityController.text,
        rawExpenses: rawMap,
      );
      setState(() {
        _validationErrorKey = null;
        _currentResult = result;
      });
    } on CostValidationException catch (e) {
      setState(() {
        _validationErrorKey = e.errorKey;
        _currentResult = null;
      });
    }
  }

  void _clearAll() {
    _quantityController.clear();
    for (final c in _expenseControllers.values) {
      c.clear();
    }
    setState(() {
      _validationErrorKey = null;
      _currentResult = null;
    });
  }

  Future<void> _saveCurrent(AppLocalizations l10n) async {
    final res = _currentResult;
    if (res == null || _saving) return;
    setState(() => _saving = true);
    try {
      await _repo.save(res);
      await _loadSaved();
      await widget.onRecordsChanged?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.t('cost_saved_toast'))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmAndDeleteSaved(AppLocalizations l10n, String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('delete_confirm_title')),
        content: Text(l10n.t('delete_confirm_cost_body')),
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
    await _deleteSaved(id);
  }

  Future<void> _deleteSaved(String id) async {
    await _repo.deleteById(id);
    _compareIds.remove(id);
    if (_comparison != null &&
        (_comparison!.first.id == id || _comparison!.second.id == id)) {
      _comparison = null;
    }
    await _loadSaved();
    await widget.onRecordsChanged?.call();
  }

  Future<void> _refreshMarketPrices() async {
    final marketRepo = widget.marketRepository;
    if (marketRepo == null || _loadingMarket) return;
    setState(() => _loadingMarket = true);
    try {
      final res = await marketRepo.getReferencePrices(
        widget.selectedCrop,
        forceRefresh: true,
      );
      if (!mounted) return;
      setState(() {
        _marketResult = res;
        _loadingMarket = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMarket = false);
    }
  }

  void _toggleCompare(String id) {
    setState(() {
      if (_compareIds.contains(id)) {
        _compareIds.remove(id);
      } else {
        if (_compareIds.length >= 2) {
          _compareIds.remove(_compareIds.first);
        }
        _compareIds.add(id);
      }
      _comparison = null;
    });
  }

  void _runCompare() {
    if (_compareIds.length != 2) return;
    final selected = _saved.where((r) => _compareIds.contains(r.id)).toList();
    if (selected.length != 2) return;
    setState(() {
      _comparison = CostCalculator.compare(selected[0], selected[1]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return SingleChildScrollView(
      padding: AppSpacing.pagePadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeaderCard(l10n),
          const SizedBox(height: AppSpacing.md),
          _buildCropAndModeCard(l10n),
          const SizedBox(height: AppSpacing.md),
          _buildInputsCard(l10n),
          if (_validationErrorKey != null) ...[
            const SizedBox(height: AppSpacing.md),
            _buildErrorBanner(l10n.t(_validationErrorKey!)),
          ],
          if (_currentResult != null) ...[
            const SizedBox(height: AppSpacing.md),
            _buildResultCard(l10n, _currentResult!),
          ],
          if (widget.marketRepository != null) ...[
            const SizedBox(height: AppSpacing.lg),
            _buildMarketReferenceCard(l10n),
          ],
          const SizedBox(height: AppSpacing.lg),
          _buildSavedSection(l10n),
          if (_comparison != null) ...[
            const SizedBox(height: AppSpacing.md),
            _buildComparisonCard(l10n, _comparison!),
          ],
        ],
      ),
    );
  }

  Widget _buildHeaderCard(AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.paleGreen,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.calculate_outlined, color: AppTheme.forestGreen),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.t('cost_title'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppTheme.forestGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l10n.t('cost_user_entered_notice'),
            style: const TextStyle(fontSize: 12.5, color: AppTheme.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _buildCropAndModeCard(AppLocalizations l10n) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: CropType.values.map((crop) {
                final selected = crop == widget.selectedCrop;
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
                  onSelected: (_) => widget.onCropChanged(crop),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.t('cost_mode_label'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            SegmentedButton<EstimationMode>(
              segments: [
                ButtonSegment(
                  value: EstimationMode.perAcre,
                  label: Text(l10n.t('cost_mode_per_acre')),
                ),
                ButtonSegment(
                  value: EstimationMode.perPlant,
                  label: Text(l10n.t('cost_mode_per_plant')),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (sel) {
                setState(() {
                  _mode = sel.first;
                  _validationErrorKey = null;
                  _currentResult = null;
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputsCard(AppLocalizations l10n) {
    final qtyLabel = _mode == EstimationMode.perAcre
        ? l10n.t('cost_acres_label')
        : l10n.t('cost_plants_label');
    final hintText = _mode == EstimationMode.perAcre
        ? l10n.t('cost_per_acre_hint')
        : l10n.t('cost_per_plant_hint');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('cost_quantity_field'),
              controller: _quantityController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: qtyLabel,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hintText,
              style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 10),
            ..._activeCategories.map((cat) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  key: Key('cost_field_${cat.id}'),
                  controller: _expenseControllers[cat],
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: l10n.expenseCategoryName(cat.id),
                    prefixText: '₹ ',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              );
            }),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    key: const Key('cost_calculate_button'),
                    onPressed: _calculate,
                    child: Text(l10n.t('cost_calculate_btn')),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  key: const Key('cost_clear_button'),
                  onPressed: _clearAll,
                  child: Text(l10n.t('cost_clear_btn')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.mutedGoldBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.mutedGold),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppTheme.warningAmber),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  Widget _buildResultCard(AppLocalizations l10n, CostEstimateRecord r) {
    return Card(
      color: AppTheme.softSurface,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.t('cost_result_title'),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: AppTheme.forestGreen,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${l10n.t('cost_total_label')}: ${CostCalculator.formatInr(r.totalCost)}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            if (r.costPerAcre != null) ...[
              const SizedBox(height: 4),
              Text(
                '${l10n.t('cost_per_acre_label')}: ${CostCalculator.formatInr(r.costPerAcre!)} (${r.quantity.toStringAsFixed(2)} ac)',
                style: const TextStyle(fontSize: 13),
              ),
            ],
            if (r.costPerPlant != null) ...[
              const SizedBox(height: 4),
              Text(
                '${l10n.t('cost_per_plant_label')}: ${CostCalculator.formatInr(r.costPerPlant!)} (${r.quantity.toStringAsFixed(0)} plants)',
                style: const TextStyle(fontSize: 13),
              ),
            ],
            if (r.highestCategory != null) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.mutedGoldBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.mutedGold.withValues(alpha: 0.7)),
                ),
                child: Text(
                  '${l10n.t('cost_highest_label')}: ${l10n.expenseCategoryName(r.highestCategory!.id)}',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
            const Divider(height: 18),
            Text(
              l10n.t('cost_breakdown_label'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 6),
            ...r.breakdown.map((item) {
              final pct = (item.shareRatio * 100).toStringAsFixed(1);
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        l10n.expenseCategoryName(item.category.id),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${CostCalculator.formatInr(item.totalAmount)} ($pct%)',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                key: const Key('cost_save_button'),
                onPressed: _saving ? null : () => _saveCurrent(l10n),
                icon: const Icon(Icons.save_outlined),
                label: Text(l10n.t('cost_save_btn')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSavedSection(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                l10n.t('cost_saved_header'),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
            if (_compareIds.length == 2)
              OutlinedButton(
                onPressed: _runCompare,
                child: Text(l10n.t('cost_compare_btn')),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_saved.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                l10n.t('cost_no_saved'),
                style: const TextStyle(color: AppTheme.textSecondary),
              ),
            ),
          )
        else
          ..._saved.map((rec) {
            final isChecked = _compareIds.contains(rec.id);
            final modeLabel = rec.mode == EstimationMode.perAcre
                ? '${l10n.t('cost_mode_per_acre')} (${rec.quantity.toStringAsFixed(2)})'
                : '${l10n.t('cost_mode_per_plant')} (${rec.quantity.toStringAsFixed(0)})';
            final dateLabel = rec.createdAt.toLocal().toString().substring(0, 16);
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Checkbox(
                  value: isChecked,
                  onChanged: (_) => _toggleCompare(rec.id),
                ),
                title: Text(
                  '${l10n.cropName(rec.crop)} — ${CostCalculator.formatInr(rec.totalCost)}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: Text('$modeLabel • $dateLabel',
                    style: const TextStyle(fontSize: 12)),
                trailing: IconButton(
                  tooltip: l10n.t('cost_delete_btn'),
                  icon: const Icon(Icons.delete_outline, color: AppTheme.warningAmber),
                  onPressed: () => _confirmAndDeleteSaved(l10n, rec.id),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildComparisonCard(
    AppLocalizations l10n,
    CostComparisonResult cmp,
  ) {
    return Card(
      color: AppTheme.mutedGoldBg,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.t('cost_compare_title'),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
                color: AppTheme.warningAmber,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'A: ${l10n.cropName(cmp.first.crop)} — ${CostCalculator.formatInr(cmp.first.totalCost)}${cmp.first.costPerAcre != null ? " (${l10n.t('cost_per_acre_label')}: ${CostCalculator.formatInr(cmp.first.costPerAcre!)})" : cmp.first.costPerPlant != null ? " (${l10n.t('cost_per_plant_label')}: ${CostCalculator.formatInr(cmp.first.costPerPlant!)})" : ""}',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 2),
            Text(
              'B: ${l10n.cropName(cmp.second.crop)} — ${CostCalculator.formatInr(cmp.second.totalCost)}${cmp.second.costPerAcre != null ? " (${l10n.t('cost_per_acre_label')}: ${CostCalculator.formatInr(cmp.second.costPerAcre!)})" : cmp.second.costPerPlant != null ? " (${l10n.t('cost_per_plant_label')}: ${CostCalculator.formatInr(cmp.second.costPerPlant!)})" : ""}',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              '${l10n.t('cost_compare_diff')}: ${CostCalculator.formatInr(cmp.totalDifference)}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMarketReferenceCard(AppLocalizations l10n) {
    final res = _marketResult;
    String statusMessage;
    if (res == null) {
      statusMessage = l10n.t('mkt_disclaimer');
    } else {
      statusMessage = switch (res.status) {
        MarketStatus.verified => '',
        MarketStatus.expiredCache => l10n.t('mkt_expired'),
        MarketStatus.providerUnconfigured => l10n.t('mkt_unconfigured'),
        MarketStatus.offlineUnavailable => l10n.t('mkt_offline'),
        MarketStatus.upstreamUnavailable => l10n.t('mkt_unavailable'),
      };
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.storefront_outlined, color: AppTheme.forestGreen),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${l10n.t('mkt_title')} — ${l10n.cropName(widget.selectedCrop)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              l10n.t('mkt_disclaimer'),
              style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('mkt_refresh_button'),
              onPressed: _loadingMarket ? null : _refreshMarketPrices,
              icon: _loadingMarket
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh, size: 16),
              label: Text(l10n.t('mkt_refresh_btn')),
            ),
            if (res != null && res.hasLivePrices) ...[
              const SizedBox(height: 8),
              ...res.items.take(3).map(
                (q) => Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.softSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${q.market} (${q.district}, ${q.state})',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${q.commodity} • ${l10n.t('mkt_modal_price')}: ₹${q.modalPrice.toStringAsFixed(0)}/${q.unit.replaceAll('INR/', '')} '
                        '(${l10n.t('mkt_range_price')}: ₹${q.minPrice.toStringAsFixed(0)}–₹${q.maxPrice.toStringAsFixed(0)})',
                        style: const TextStyle(fontSize: 12),
                      ),
                      Text(
                        '${l10n.t('mkt_arrival_date')}: ${q.arrivalDate} • ${res.source}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ] else if (res != null && statusMessage.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                statusMessage,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.warningAmber,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
