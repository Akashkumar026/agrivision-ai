import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import '../theme/app_typography.dart';

/// Standardized section card with consistent corner radius, subtle outline, and padding.
class AgriSectionCard extends StatelessWidget {
  const AgriSectionCard({
    super.key,
    required this.child,
    this.title,
    this.icon,
    this.trailing,
    this.backgroundColor,
    this.borderColor,
    this.padding = AppSpacing.cardPadding,
  });

  final Widget child;
  final String? title;
  final IconData? icon;
  final Widget? trailing;
  final Color? backgroundColor;
  final Color? borderColor;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: backgroundColor ?? AppTheme.pureWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        side: BorderSide(color: borderColor ?? AppTheme.borderSubtle),
      ),
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: AppTheme.forestGreen, size: 18),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Expanded(
                    child: Text(title!, style: AppTypography.sectionTitle),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

/// Pale-green top banner for feature introductions and summaries.
class AgriHeroBanner extends StatelessWidget {
  const AgriHeroBanner({
    super.key,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: AppSpacing.cardPadding,
      decoration: BoxDecoration(
        color: AppTheme.paleGreen,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        border: Border.all(
          color: AppTheme.forestGreen.withValues(alpha: 0.16),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.pageTitle),
                const SizedBox(height: AppSpacing.xs),
                Text(subtitle, style: AppTypography.bodyMuted),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.sm),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Compact pill chip for status indicators (Online/Offline, Verified/Pending, Crop tags).
class AgriStatusChip extends StatelessWidget {
  const AgriStatusChip({
    super.key,
    required this.label,
    this.icon,
    this.isPositive = true,
    this.isWarning = false,
  });

  final String label;
  final IconData? icon;
  final bool isPositive;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final bg = isWarning
        ? AppTheme.mutedGoldBg
        : (isPositive ? AppTheme.paleGreen : AppTheme.softSurface);
    final fg = isWarning
        ? AppTheme.warningAmber
        : (isPositive ? AppTheme.forestGreen : AppTheme.textSecondary);
    final border = isWarning
        ? AppTheme.mutedGold
        : (isPositive
            ? AppTheme.forestGreen.withValues(alpha: 0.35)
            : AppTheme.borderSubtle);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: isWarning ? AppTheme.textPrimary : fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tinted educational/warning disclosure box used for safety notices and limitations.
class AgriNoticeBox extends StatelessWidget {
  const AgriNoticeBox({
    super.key,
    required this.text,
    this.icon,
    this.isWarning = false,
  });

  final String text;
  final IconData? icon;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: AppSpacing.noticePadding,
      decoration: BoxDecoration(
        color: isWarning ? AppTheme.mutedGoldBg : AppTheme.softSurface,
        borderRadius: BorderRadius.circular(AppSpacing.inputRadius),
        border: Border.all(
          color: isWarning ? AppTheme.mutedGold : AppTheme.borderSubtle,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 16,
              color: isWarning ? AppTheme.warningAmber : AppTheme.forestGreen,
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(
            child: Text(text, style: AppTypography.caption.copyWith(color: AppTheme.textPrimary)),
          ),
        ],
      ),
    );
  }
}

/// Standardized full-height action buttons aligned across all forms and cards.
class AgriPrimaryButton extends StatelessWidget {
  const AgriPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.buttonHeight),
      child: icon != null
          ? ElevatedButton.icon(
              onPressed: onPressed,
              icon: Icon(icon, size: 18),
              label: Text(label),
            )
          : ElevatedButton(
              onPressed: onPressed,
              child: Text(label),
            ),
    );
  }
}

class AgriSecondaryButton extends StatelessWidget {
  const AgriSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.buttonHeight),
      child: icon != null
          ? OutlinedButton.icon(
              onPressed: onPressed,
              icon: Icon(icon, size: 18),
              label: Text(label),
            )
          : OutlinedButton(
              onPressed: onPressed,
              child: Text(label),
            ),
    );
  }
}

/// Consistent empty state card avoiding blank areas.
class AgriEmptyState extends StatelessWidget {
  const AgriEmptyState({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
  });

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return AgriSectionCard(
      child: Row(
        children: [
          Icon(icon, color: AppTheme.textSecondary, size: 22),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(message, style: AppTypography.bodyMuted),
          ),
        ],
      ),
    );
  }
}
