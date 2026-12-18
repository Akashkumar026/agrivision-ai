import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/field_collection_repository.dart';
import '../../domain/crop_type.dart';

/// Offline card allowing the project team to log real captured field photo metadata
/// toward the 30+ genuine photograph requirement without fabricating images.
class FieldCollectionCard extends StatefulWidget {
  const FieldCollectionCard({
    super.key,
    required this.selectedCrop,
    required this.hasImageSelected,
    this.repository,
    this.suggestedCondition = '',
  });

  final CropType selectedCrop;
  final bool hasImageSelected;
  final FieldCollectionRepository? repository;
  final String suggestedCondition;

  @override
  State<FieldCollectionCard> createState() => _FieldCollectionCardState();
}

class _FieldCollectionCardState extends State<FieldCollectionCard> {
  late final FieldCollectionRepository _repository;
  List<FieldPhotoEntry> _entries = const [];
  final TextEditingController _conditionCtrl = TextEditingController();
  final TextEditingController _locationCtrl = TextEditingController();
  String _lighting = 'daylight';
  String _framing = 'close_up';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? LocalFieldCollectionRepository();
    _conditionCtrl.text = widget.suggestedCondition;
    _load();
  }

  @override
  void dispose() {
    _conditionCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final loaded = await _repository.loadAll();
    if (!mounted) return;
    setState(() => _entries = loaded);
  }

  Future<void> _logEntry(AppLocalizations l10n) async {
    if (_saving) return;
    setState(() => _saving = true);
    final now = DateTime.now();
    final entry = FieldPhotoEntry(
      imageId: 'team_${widget.selectedCrop.id}_${now.millisecondsSinceEpoch}',
      crop: widget.selectedCrop,
      suspectedCondition: _conditionCtrl.text.trim().isEmpty
          ? 'unverified_observation'
          : _conditionCtrl.text.trim(),
      captureDate: now,
      collectionMethod: 'phone_camera',
      locationDistrictState: _locationCtrl.text.trim().isEmpty
          ? 'unspecified_district'
          : _locationCtrl.text.trim(),
      lightingCondition: _lighting,
      distanceFraming: _framing,
    );
    await _repository.addEntry(entry);
    final updated = await _repository.loadAll();
    if (!mounted) return;
    setState(() {
      _entries = updated;
      _saving = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.t('field_collect_saved_toast'))),
    );
  }

  Future<void> _copyCsv(AppLocalizations l10n) async {
    final csv = await _repository.exportCsv();
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.t('field_collect_copied_toast'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final loggedCount = _entries.length;
    final remaining = (FieldCollectionRepository.requiredTargetCount - loggedCount)
        .clamp(0, FieldCollectionRepository.requiredTargetCount);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.add_a_photo_outlined,
                  color: AppTheme.forestGreen,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.t('field_collect_title'),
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
              l10n.t('field_collect_subtitle'),
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.mutedGoldBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.mutedGold),
              ),
              child: Text(
                l10n.tArgs('field_collect_progress', {
                  'count': '$loggedCount',
                  'remaining': '$remaining',
                }),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
            if (widget.hasImageSelected) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _conditionCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: l10n.t('field_collect_condition_hint'),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _locationCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: l10n.t('field_collect_location_hint'),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  DropdownButton<String>(
                    value: _lighting,
                    isDense: true,
                    items: const [
                      DropdownMenuItem(value: 'daylight', child: Text('Daylight')),
                      DropdownMenuItem(value: 'overcast', child: Text('Overcast')),
                      DropdownMenuItem(value: 'shade', child: Text('Shade')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _lighting = v);
                    },
                  ),
                  DropdownButton<String>(
                    value: _framing,
                    isDense: true,
                    items: const [
                      DropdownMenuItem(value: 'close_up', child: Text('Close-up')),
                      DropdownMenuItem(value: 'mid_canopy', child: Text('Mid-canopy')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _framing = v);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: _saving ? null : () => _logEntry(l10n),
                    icon: const Icon(Icons.playlist_add_check, size: 18),
                    label: Text(l10n.t('field_collect_btn')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _copyCsv(l10n),
                    icon: const Icon(Icons.copy_all_outlined, size: 18),
                    label: Text(l10n.t('field_collect_export_btn')),
                  ),
                ],
              ),
            ] else if (_entries.isEmpty) ...[
              const SizedBox(height: 8),
              Text(
                l10n.t('field_collect_empty'),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
            if (_entries.isNotEmpty) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _copyCsv(l10n),
                icon: const Icon(Icons.copy_all_outlined, size: 16),
                label: Text(l10n.t('field_collect_export_btn')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
