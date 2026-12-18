import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/gradcam_generator.dart';

enum _HeatMapViewMode { overlay, original, compare }

/// Interactive offline Grad-CAM visual explanation card with transparency slider,
/// Original vs Overlay vs Side-by-Side modes, color legend, and non-segmentation disclaimer.
class GradCamHeatmapCard extends StatefulWidget {
  const GradCamHeatmapCard({
    super.key,
    required this.originalImageBytes,
    required this.explanation,
    required this.l10n,
  });

  final Uint8List originalImageBytes;
  final GradCamExplanation explanation;
  final AppLocalizations l10n;

  @override
  State<GradCamHeatmapCard> createState() => _GradCamHeatmapCardState();
}

class _GradCamHeatmapCardState extends State<GradCamHeatmapCard> {
  _HeatMapViewMode _mode = _HeatMapViewMode.overlay;
  double _opacity = 0.72;

  Widget _buildImageCanvas({required bool showOverlay, double maxSize = 240}) {
    final baseBytes =
        widget.explanation.alignedPreviewPngBytes ?? widget.originalImageBytes;
    final fitMode = widget.explanation.alignedPreviewPngBytes != null
        ? BoxFit.fill
        : BoxFit.contain;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSize, maxWidth: maxSize),
        child: AspectRatio(
          aspectRatio: 1.0,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(
                  baseBytes,
                  fit: fitMode,
                  gaplessPlayback: true,
                ),
                if (showOverlay)
                  Opacity(
                    opacity: _opacity,
                    child: Image.memory(
                      widget.explanation.overlayPngBytes,
                      fit: BoxFit.fill,
                      gaplessPlayback: true,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.gradient_outlined,
                  color: AppTheme.forestGreen,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.t('gradcam_title'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: Text(l10n.t('gradcam_mode_overlay')),
                  selected: _mode == _HeatMapViewMode.overlay,
                  onSelected: (_) =>
                      setState(() => _mode = _HeatMapViewMode.overlay),
                ),
                ChoiceChip(
                  label: Text(l10n.t('gradcam_mode_original')),
                  selected: _mode == _HeatMapViewMode.original,
                  onSelected: (_) =>
                      setState(() => _mode = _HeatMapViewMode.original),
                ),
                ChoiceChip(
                  label: Text(l10n.t('gradcam_mode_split')),
                  selected: _mode == _HeatMapViewMode.compare,
                  onSelected: (_) =>
                      setState(() => _mode = _HeatMapViewMode.compare),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_mode == _HeatMapViewMode.compare)
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.t('gradcam_mode_original'),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        _buildImageCanvas(showOverlay: false, maxSize: 155),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.t('gradcam_mode_overlay'),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        _buildImageCanvas(showOverlay: true, maxSize: 155),
                      ],
                    ),
                  ),
                ],
              )
            else
              _buildImageCanvas(showOverlay: _mode == _HeatMapViewMode.overlay),
            if (_mode != _HeatMapViewMode.original) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${l10n.t('gradcam_opacity_label')}: ${(_opacity * 100).round()}%',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              Slider(
                value: _opacity,
                min: 0.15,
                max: 0.90,
                divisions: 15,
                activeColor: AppTheme.forestGreen,
                onChanged: (v) => setState(() => _opacity = v),
              ),
              Container(
                height: 10,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: AppTheme.borderSubtle),
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFFFFFFFF),
                      Color(0xFFFFE020),
                      Color(0xFFFF760C),
                      Color(0xFFEB1C1C),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      l10n.t('gradcam_legend_low'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.t('gradcam_legend_high'),
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AppTheme.softSurface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.borderSubtle),
              ),
              child: Text(
                l10n.t('gradcam_disclaimer'),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
