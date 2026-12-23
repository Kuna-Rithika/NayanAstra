import 'package:flutter/material.dart';
import 'package:navastra_app/core/theme/design_tokens.dart';

/// Uppercase section heading matching modern Android / Material 3 settings style.
class NavAstraSectionHeader extends StatelessWidget {
  const NavAstraSectionHeader({
    required this.title,
    this.subtitle,
    this.trailing,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        left: NavAstraTokens.space4,
        right: NavAstraTokens.space4,
        bottom: NavAstraTokens.space8,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: NavAstraTokens.brandPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      color: NavAstraTokens.textMuted,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Compact readiness indicator chip used for Camera, GPS, Voice, and Server state.
class ReadinessChip extends StatelessWidget {
  const ReadinessChip({
    required this.icon,
    required this.label,
    required this.statusLabel,
    required this.color,
    this.isActive = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final String statusLabel;
  final Color color;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label: $statusLabel',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: NavAstraTokens.animFast,
        padding: const EdgeInsets.symmetric(
          horizontal: NavAstraTokens.space12,
          vertical: NavAstraTokens.space8,
        ),
        decoration: BoxDecoration(
          color: isActive
              ? color.withValues(alpha: 0.14)
              : NavAstraTokens.surfaceElevated,
          borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
          border: Border.all(
            color: isActive
                ? color.withValues(alpha: 0.55)
                : NavAstraTokens.outlineSubtle,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '$label • $statusLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: NavAstraTokens.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum StatusBannerTone { warning, critical, info }

/// Unified error, warning, permission, and status banner component.
class StatusBanner extends StatelessWidget {
  const StatusBanner({
    required this.message,
    required this.icon,
    this.title,
    this.tone = StatusBannerTone.warning,
    this.semanticPrefix,
    this.liveRegion = true,
    this.action,
    super.key,
  });

  final String message;
  final IconData icon;
  final String? title;
  final StatusBannerTone tone;
  final String? semanticPrefix;
  final bool liveRegion;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final (bg, border, iconColor) = switch (tone) {
      StatusBannerTone.critical => (
          NavAstraTokens.criticalSurface,
          NavAstraTokens.critical,
          NavAstraTokens.criticalBright,
        ),
      StatusBannerTone.warning => (
          NavAstraTokens.warningSurface,
          NavAstraTokens.warning.withValues(alpha: 0.7),
          NavAstraTokens.warning,
        ),
      StatusBannerTone.info => (
          NavAstraTokens.surfaceTonal,
          NavAstraTokens.brandPrimary.withValues(alpha: 0.6),
          NavAstraTokens.brandPrimary,
        ),
    };

    return Semantics(
      liveRegion: liveRegion,
      label: semanticPrefix != null ? '$semanticPrefix: $message' : message,
      child: Container(
        padding: const EdgeInsets.all(NavAstraTokens.space16),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
          border: Border.all(color: border, width: 1.25),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: iconColor, size: 22),
                const SizedBox(width: NavAstraTokens.space12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != null) ...[
                        Text(
                          title!,
                          style: TextStyle(
                            color: iconColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                      ],
                      Text(
                        message,
                        style: const TextStyle(
                          color: NavAstraTokens.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (action != null) ...[
              const SizedBox(height: NavAstraTokens.space12),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Tonal icon badge used in Android-style grouped settings rows.
class SettingsIconBadge extends StatelessWidget {
  const SettingsIconBadge({
    required this.icon,
    this.color = NavAstraTokens.brandPrimary,
    super.key,
  });

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(NavAstraTokens.radiusSm),
      ),
      child: Icon(icon, color: color, size: 22),
    );
  }
}
