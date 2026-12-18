import 'package:flutter/material.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/network/connectivity_monitor.dart';
import '../../../core/theme/app_theme.dart';
import '../../weather/domain/weather_models.dart';

enum ModelHealthState {
  loading,
  ready,
  unavailable,
}

/// Centralized Home Dashboard connecting all four core farmer workflows,
/// online/offline sync status, model readiness, and Open-Meteo advisories.
class HomeDashboardScreen extends StatelessWidget {
  const HomeDashboardScreen({
    super.key,
    required this.connectionStatus,
    required this.lastSuccessfulSyncAt,
    required this.modelHealthState,
    required this.syncing,
    required this.syncQueued,
    required this.screeningCount,
    required this.costEstimateCount,
    required this.selectedRegion,
    required this.regions,
    required this.weatherSnapshot,
    required this.loadingWeather,
    required this.onRegionChanged,
    required this.onRefreshAll,
    required this.onOpenDetect,
    required this.onOpenGuide,
    required this.onOpenCost,
    required this.onOpenRecords,
  });

  final ConnectionStatus connectionStatus;
  final DateTime? lastSuccessfulSyncAt;
  final ModelHealthState modelHealthState;
  final bool syncing;
  final bool syncQueued;
  final int screeningCount;
  final int costEstimateCount;
  final CropRegionPreset selectedRegion;
  final List<CropRegionPreset> regions;
  final WeatherSnapshot? weatherSnapshot;
  final bool loadingWeather;
  final ValueChanged<CropRegionPreset> onRegionChanged;
  final VoidCallback onRefreshAll;
  final VoidCallback onOpenDetect;
  final VoidCallback onOpenGuide;
  final VoidCallback onOpenCost;
  final VoidCallback onOpenRecords;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isNarrow = MediaQuery.sizeOf(context).width < 360;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildWelcomeAndStatusCard(l10n),
          const SizedBox(height: 14),
          _buildActionGrid(l10n, isNarrow: isNarrow),
          const SizedBox(height: 14),
          _buildWeatherCard(l10n),
          const SizedBox(height: 14),
          _buildDisclaimerCard(l10n),
        ],
      ),
    );
  }

  Widget _buildWelcomeAndStatusCard(AppLocalizations l10n) {
    final isOnline = connectionStatus == ConnectionStatus.online;
    final syncDateText = lastSuccessfulSyncAt == null
        ? l10n.t('last_sync_never')
        : lastSuccessfulSyncAt!.toLocal().toString().substring(0, 16);

    final modelStatusText = switch (modelHealthState) {
      ModelHealthState.ready => l10n.t('model_status_ready_short'),
      ModelHealthState.loading => l10n.t('model_status_loading_short'),
      ModelHealthState.unavailable => l10n.t('model_status_error_short'),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.paleGreen,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.eco, color: AppTheme.forestGreen),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.t('home_welcome_title'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: AppTheme.forestGreen,
                  ),
                ),
              ),
              _statusPill(
                label: connectionStatus == ConnectionStatus.checking
                    ? l10n.t('status_checking')
                    : (isOnline
                        ? l10n.t('status_online')
                        : l10n.t('offline_badge')),
                online: isOnline,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l10n.t('home_welcome_subtitle'),
            style: const TextStyle(fontSize: 12.5, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _infoBadge(
                Icons.sync,
                '${l10n.t('last_sync_label')}: $syncDateText',
              ),
              _infoBadge(
                Icons.memory_outlined,
                '${l10n.t('model_status_label')}: $modelStatusText',
              ),
            ],
          ),
          if (syncQueued) ...[
            const SizedBox(height: 6),
            Text(
              l10n.t('sync_queued_msg'),
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.warningAmber,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('home_sync_button'),
              onPressed: syncing ? null : onRefreshAll,
              icon: syncing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh, size: 18),
              label: Text(
                syncing
                    ? l10n.t('sync_in_progress')
                    : l10n.t('sync_refresh_btn'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionGrid(AppLocalizations l10n, {required bool isNarrow}) {
    final totalRecords = screeningCount + costEstimateCount;
    final cards = [
      _DashboardTile(
        key: const Key('home_card_detect'),
        icon: Icons.camera_alt_outlined,
        title: l10n.t('home_card_detect'),
        description: l10n.t('home_card_detect_desc'),
        accent: AppTheme.forestGreen,
        onTap: onOpenDetect,
      ),
      _DashboardTile(
        key: const Key('home_card_guide'),
        icon: Icons.menu_book_outlined,
        title: l10n.t('home_card_guide'),
        description: l10n.t('home_card_guide_desc'),
        accent: AppTheme.forestGreen,
        onTap: onOpenGuide,
      ),
      _DashboardTile(
        key: const Key('home_card_cost'),
        icon: Icons.calculate_outlined,
        title: l10n.t('home_card_cost'),
        description: l10n.t('home_card_cost_desc'),
        accent: AppTheme.mutedGold,
        onTap: onOpenCost,
      ),
      _DashboardTile(
        key: const Key('home_card_records'),
        icon: Icons.folder_copy_outlined,
        title: '${l10n.t('home_card_records')} ($totalRecords)',
        description: l10n.t('home_card_records_desc'),
        accent: AppTheme.forestGreen,
        onTap: onOpenRecords,
      ),
    ];

    if (isNarrow) {
      return Column(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            cards[i],
          ],
        ],
      );
    }

    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 10),
            Expanded(child: cards[1]),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cards[2]),
            const SizedBox(width: 10),
            Expanded(child: cards[3]),
          ],
        ),
      ],
    );
  }

  Widget _buildWeatherCard(AppLocalizations l10n) {
    final wx = weatherSnapshot;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.wb_sunny_outlined, color: AppTheme.forestGreen),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.t('wx_title'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                if (loadingWeather)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: const Key('wx_region_dropdown'),
              initialValue: selectedRegion.id,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l10n.t('wx_region_label'),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: regions
                  .map(
                    (r) => DropdownMenuItem<String>(
                      value: r.id,
                      child: Text(r.label, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: (id) {
                if (id == null) return;
                final picked = regions.firstWhere((r) => r.id == id);
                onRegionChanged(picked);
              },
            ),
            const SizedBox(height: 10),
            if (wx == null || !wx.available)
              Text(
                l10n.t('wx_offline_unavailable'),
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.textSecondary,
                ),
              )
            else ...[
              if (wx.isExpired)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.mutedGoldBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.mutedGold),
                  ),
                  child: Text(
                    l10n.t('wx_expired_banner'),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.warningAmber,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (wx.temperatureC != null)
                    _infoBadge(
                      Icons.thermostat_outlined,
                      '${l10n.t('wx_temp')}: ${wx.temperatureC!.toStringAsFixed(1)} °C',
                    ),
                  if (wx.humidityPct != null)
                    _infoBadge(
                      Icons.water_drop_outlined,
                      '${l10n.t('wx_humidity')}: ${wx.humidityPct!.toStringAsFixed(0)}%',
                    ),
                  if (wx.precipitationMm != null)
                    _infoBadge(
                      Icons.grain_outlined,
                      '${l10n.t('wx_precip')}: ${wx.precipitationMm!.toStringAsFixed(1)} mm',
                    ),
                  if (wx.windSpeedKmh != null)
                    _infoBadge(
                      Icons.air_outlined,
                      '${l10n.t('wx_wind')}: ${wx.windSpeedKmh!.toStringAsFixed(1)} km/h',
                    ),
                  if (wx.soilTemperature0cm != null)
                    _infoBadge(
                      Icons.landscape_outlined,
                      '${l10n.t('wx_soil_temp')}: ${wx.soilTemperature0cm!.toStringAsFixed(1)} °C',
                    ),
                ],
              ),
              const SizedBox(height: 8),
              ...wx.advisories.map(
                (adv) => Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: adv.isWarning
                        ? AppTheme.mutedGoldBg
                        : AppTheme.softSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: adv.isWarning
                          ? AppTheme.mutedGold
                          : AppTheme.borderSubtle,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.advisoryTitle(adv.code),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: adv.isWarning
                              ? AppTheme.warningAmber
                              : AppTheme.forestGreen,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.advisoryBody(adv),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
              Text(
                '${l10n.t('wx_source_label')}: ${wx.source} • '
                '${wx.isFromCache ? l10n.t('wx_cached_label') : l10n.t('wx_live_label')}: '
                '${wx.retrievedAt.toLocal().toString().substring(0, 16)}'
                '${wx.sourceUpdatedAt != null ? " (${wx.sourceUpdatedAt})" : ""}',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDisclaimerCard(AppLocalizations l10n) {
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

  Widget _statusPill({required String label, required bool online}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: online ? AppTheme.forestGreen : AppTheme.mutedGoldBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: online ? AppTheme.forestGreen : AppTheme.mutedGold,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: online ? AppTheme.pureWhite : AppTheme.warningAmber,
        ),
      ),
    );
  }

  Widget _infoBadge(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.pureWhite,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: 5),
                child: Icon(icon, size: 14, color: AppTheme.forestGreen),
              ),
            ),
            TextSpan(
              text: text,
              style: const TextStyle(fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardTile extends StatelessWidget {
  const _DashboardTile({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: AppTheme.paleGreen,
                child: Icon(icon, size: 20, color: accent),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
