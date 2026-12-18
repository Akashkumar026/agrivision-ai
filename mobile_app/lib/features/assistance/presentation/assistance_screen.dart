import 'package:flutter/material.dart';

import '../../../core/cache/controlled_cache_store.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../diagnosis/domain/crop_type.dart';
import '../data/hybrid_knowledge_repository.dart';
import '../data/knowledge_base_repository.dart';
import '../domain/knowledge_models.dart';

/// Offline Farmer Assistance & Verified Knowledge Base browser.
class FarmerAssistanceScreen extends StatefulWidget {
  const FarmerAssistanceScreen({
    super.key,
    required this.selectedCrop,
    required this.onCropChanged,
    this.repository,
    this.cacheStore,
  });

  final CropType selectedCrop;
  final ValueChanged<CropType> onCropChanged;
  final KnowledgeBaseRepository? repository;
  final ControlledCacheStore? cacheStore;

  @override
  State<FarmerAssistanceScreen> createState() => _FarmerAssistanceScreenState();
}

class _FarmerAssistanceScreenState extends State<FarmerAssistanceScreen> {
  late final KnowledgeBaseRepository _repo;
  KnowledgeBaseData? _data;
  String? _error;
  bool _loading = true;
  bool _refreshing = false;
  String? _expandedDiseaseId;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? OfflineAssetKnowledgeBaseRepository();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final loaded = await _repo.load();
      if (!mounted) return;
      setState(() {
        _data = loaded;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _refreshOnline(AppLocalizations l10n) async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      if (_repo is HybridKnowledgeBaseRepository) {
        final res = await _repo.refresh(forceRefresh: true);
        if (!mounted) return;
        setState(() {
          _data = res.data;
          _refreshing = false;
        });
        final msg = res.updatedFromNetwork
            ? l10n.t('kb_updated_toast')
            : res.queuedForReconnect
                ? l10n.t('kb_queued_toast')
                : (res.errorMessage ?? l10n.t('kb_provenance_bundled'));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      } else {
        await _loadData();
        if (mounted) setState(() => _refreshing = false);
      }
    } catch (_) {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _clearOnlineCache(AppLocalizations l10n) async {
    final store = widget.cacheStore ?? ControlledCacheStore();
    await store.clearCacheOnly();
    await _loadData();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.t('kb_cache_cleared_toast'))),
    );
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

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null || _data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Card(
            color: AppTheme.mutedGoldBg,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.t('kb_error_title'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.warningAmber,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(_error ?? 'Unknown error', textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _loadData,
                    child: Text(l10n.t('retry_load')),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final data = _data!;
    final cropGuide = data.getCrop(widget.selectedCrop);
    final diseases = data.diseasesForCrop(widget.selectedCrop);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeaderBanner(l10n),
          const SizedBox(height: 10),
          _buildProvenanceCard(l10n, data),
          if (l10n.langCode != 'en') ...[
            const SizedBox(height: 10),
            _buildTranslationNotice(l10n),
          ],
          const SizedBox(height: 14),
          _buildCropSelector(l10n),
          if (cropGuide != null) ...[
            const SizedBox(height: 14),
            _buildCropOverviewCard(l10n, data, cropGuide),
          ],
          const SizedBox(height: 14),
          Text(
            l10n.t('kb_diseases_header'),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          ...diseases.map((d) => _buildDiseaseCard(context, l10n, data, d)),
          const SizedBox(height: 14),
          Text(
            l10n.t('kb_procedures_header'),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          ...data.procedures.map((p) => _buildProcedureCard(l10n, data, p)),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _showExpertDialog(context, l10n),
            icon: const Icon(Icons.support_agent_outlined),
            label: Text(l10n.t('consult_expert_btn')),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderBanner(AppLocalizations l10n) {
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
              const Icon(Icons.menu_book_outlined, color: AppTheme.forestGreen),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.t('kb_title'),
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
            l10n.t('kb_subtitle'),
            style: const TextStyle(fontSize: 12.5, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.pureWhite,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.borderSubtle),
            ),
            child: Text(
              l10n.t('kb_educational_banner'),
              style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProvenanceCard(AppLocalizations l10n, KnowledgeBaseData data) {
    final p = data.provenance;
    final modeText = switch (p.mode) {
      KbSourceMode.bundledBaseline => l10n.t('kb_provenance_bundled'),
      KbSourceMode.onlineSynced => l10n.t('kb_provenance_synced'),
      KbSourceMode.cachedSync => l10n.t('kb_provenance_cached'),
    };
    final retrievedStr = p.retrievedAt == null
        ? p.sourceUpdatedAt
        : '${p.sourceUpdatedAt} (${p.retrievedAt!.toLocal().toString().substring(0, 16)})';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$modeText • ${l10n.t('kb_last_reviewed')}: $retrievedStr',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
                color: AppTheme.forestGreen,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${p.source} (${p.sourceUrl})',
              style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  key: const Key('kb_refresh_button'),
                  onPressed: _refreshing ? null : () => _refreshOnline(l10n),
                  icon: _refreshing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync, size: 16),
                  label: Text(l10n.t('kb_refresh_btn')),
                ),
                TextButton.icon(
                  key: const Key('kb_clear_cache_button'),
                  onPressed: () => _clearOnlineCache(l10n),
                  icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                  label: Text(l10n.t('kb_clear_cache_btn')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTranslationNotice(AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.paleGreen,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Text(
        l10n.t('kb_translation_notice_complete'),
        style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
      ),
    );
  }

  Widget _buildCropSelector(AppLocalizations l10n) {
    return Wrap(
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
          onSelected: (_) {
            setState(() => _expandedDiseaseId = null);
            widget.onCropChanged(crop);
          },
        );
      }).toList(),
    );
  }

  Widget _buildCropOverviewCard(
    AppLocalizations l10n,
    KnowledgeBaseData data,
    CropGuide guide,
  ) {
    final overview = data.localizedOverview(guide.crop, l10n.langCode);
    final localizedTip = data.localizedTip(guide.crop, l10n.langCode);
    final localizedPrevention =
        data.localizedCropPrevention(guide.crop, l10n.langCode);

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
                    '${l10n.cropName(guide.crop)} (${guide.botanicalName})',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.forestGreen,
                    ),
                  ),
                ),
                Chip(
                  backgroundColor: AppTheme.paleGreen,
                  side: BorderSide.none,
                  label: Text(
                    l10n.t('kb_offline_badge'),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.forestGreen,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(overview, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 10),
            Text(
              l10n.t('kb_prevention'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 4),
            ...localizedPrevention.map(
              (p) => Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text('• $p', style: const TextStyle(fontSize: 12.5)),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.t('kb_farming_tips'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 4),
            if (localizedTip.isNotEmpty)
              Text('• $localizedTip', style: const TextStyle(fontSize: 12.5)),
          ],
        ),
      ),
    );
  }

  Widget _buildDiseaseCard(
    BuildContext context,
    AppLocalizations l10n,
    KnowledgeBaseData data,
    DiseaseGuide disease,
  ) {
    final isExpanded = _expandedDiseaseId == disease.diseaseId;
    final remedies = data.remediesForDisease(disease);
    final sources = data.sourcesForIds(disease.sourceIds);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          setState(() {
            _expandedDiseaseId = isExpanded ? null : disease.diseaseId;
          });
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      data.localizedDiseaseName(disease, l10n.langCode),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                  ),
                  Icon(
                    isExpanded ? Icons.expand_less : Icons.expand_more,
                    color: AppTheme.forestGreen,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  _statusBadge(
                    disease.isVerified
                        ? l10n.t('kb_status_verified')
                        : l10n.t('kb_status_pending'),
                    verified: disease.isVerified,
                  ),
                  Text(
                    '${l10n.t('kb_last_reviewed')}: ${disease.lastReviewed}',
                    style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                  ),
                ],
              ),
              if (isExpanded) ...[
                const Divider(height: 18),
                Text(
                  l10n.t('kb_description'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 3),
                Text(
                  data.localizedDiseaseDescription(disease, l10n.langCode),
                  style: const TextStyle(fontSize: 12.5),
                ),
                const SizedBox(height: 8),
                Text(
                  '${l10n.t('kb_cause')}: ${disease.pathogenOrCause}',
                  style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.t('kb_symptoms'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 3),
                Text(
                  data.localizedDiseaseSymptoms(disease, l10n.langCode),
                  style: const TextStyle(fontSize: 12.5),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.t('kb_prevention'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 3),
                ...data.localizedDiseasePrevention(disease, l10n.langCode).map(
                  (p) => Text('• $p', style: const TextStyle(fontSize: 12.5)),
                ),
                const SizedBox(height: 10),
                ...remedies.map((rem) => _buildRemedyTile(l10n, data, rem)),
                if (sources.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.t('kb_sources'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                  const SizedBox(height: 2),
                  ...sources.map(
                    (s) => Text(
                      '• ${s.name}',
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusBadge(String text, {required bool verified}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: verified ? AppTheme.paleGreen : AppTheme.mutedGoldBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: verified ? AppTheme.forestGreen : AppTheme.mutedGold,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: verified ? AppTheme.forestGreen : AppTheme.warningAmber,
        ),
      ),
    );
  }

  Widget _buildRemedyTile(
    AppLocalizations l10n,
    KnowledgeBaseData data,
    RemedyEntry rem,
  ) {
    final isChemical = rem.category == RemedyCategory.chemical;
    final header = switch (rem.category) {
      RemedyCategory.natural => l10n.t('kb_natural_mgmt'),
      RemedyCategory.biological => l10n.t('kb_biological_mgmt'),
      RemedyCategory.chemical => l10n.t('kb_chemical_mgmt'),
    };
    final remTitle = data.localizedRemedyTitle(rem, l10n.langCode);
    final remGuidance = data.localizedRemedyGuidance(rem, l10n.langCode);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isChemical ? AppTheme.mutedGoldBg : AppTheme.softSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isChemical ? AppTheme.mutedGold : AppTheme.borderSubtle,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$header — $remTitle',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              color: isChemical ? AppTheme.warningAmber : AppTheme.forestGreen,
            ),
          ),
          const SizedBox(height: 4),
          Text(remGuidance, style: const TextStyle(fontSize: 12.5)),
        ],
      ),
    );
  }

  Widget _buildProcedureCard(
    AppLocalizations l10n,
    KnowledgeBaseData data,
    ProcedureGuide proc,
  ) {
    final procTitle = data.localizedProcedureTitle(proc, l10n.langCode);
    final procSteps = data.localizedProcedureSteps(proc, l10n.langCode);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              procTitle,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 6),
            ...procSteps.map(
              (s) => Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text('• $s', style: const TextStyle(fontSize: 12)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
