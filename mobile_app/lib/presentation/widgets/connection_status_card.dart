import 'package:flutter/material.dart';
import 'package:navastra_app/core/theme/design_tokens.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:navastra_app/presentation/widgets/accessible_button.dart';

/// Clean Pixel-inspired backend connectivity card with animated status indicator.
class ConnectionStatusCard extends StatelessWidget {
  const ConnectionStatusCard({
    required this.controller,
    super.key,
  });

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final (icon, color, bgTint, title, subtitle) =
        switch (controller.connectionStatus) {
      ConnectionStateStatus.connected => (
          Icons.check_circle_rounded,
          NavAstraTokens.success,
          NavAstraTokens.successSurface,
          'Backend Connected',
          _connectedSubtitle(),
        ),
      ConnectionStateStatus.checking => (
          Icons.sync_rounded,
          NavAstraTokens.brandPrimary,
          NavAstraTokens.surfaceTonal,
          'Checking Server...',
          controller.baseUrl,
        ),
      ConnectionStateStatus.disconnected => (
          Icons.cloud_off_rounded,
          NavAstraTokens.criticalBright,
          NavAstraTokens.criticalSurface,
          'Backend Disconnected',
          controller.connectionError ?? 'Unable to reach ${controller.baseUrl}.',
        ),
      ConnectionStateStatus.unknown => (
          Icons.dns_rounded,
          NavAstraTokens.warning,
          NavAstraTokens.warningSurface,
          'Not Checked Yet',
          controller.baseUrl,
        ),
    };

    final isChecking =
        controller.connectionStatus == ConnectionStateStatus.checking;

    return AnimatedContainer(
      duration: NavAstraTokens.animMedium,
      decoration: BoxDecoration(
        color: NavAstraTokens.surfaceBase,
        borderRadius: BorderRadius.circular(NavAstraTokens.radiusLg),
        border: Border.all(
          color: controller.connectionStatus == ConnectionStateStatus.connected
              ? NavAstraTokens.success.withValues(alpha: 0.4)
              : controller.connectionStatus ==
                      ConnectionStateStatus.disconnected
                  ? NavAstraTokens.critical.withValues(alpha: 0.5)
                  : NavAstraTokens.outlineSubtle,
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(NavAstraTokens.space16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              label: '$title. $subtitle',
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: bgTint,
                      borderRadius:
                          BorderRadius.circular(NavAstraTokens.radiusSm),
                    ),
                    child: isChecking
                        ? const Padding(
                            padding: EdgeInsets.all(11),
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        : Icon(icon, color: color, size: 24),
                  ),
                  const SizedBox(width: NavAstraTokens.space12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                title,
                                style: TextStyle(
                                  color: color,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            color: NavAstraTokens.textSecondary,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: NavAstraTokens.space12),
            AccessibleButton(
              label: isChecking ? 'Checking...' : 'Test Connection',
              icon: Icons.wifi_tethering_rounded,
              semanticHint: 'Checks if the NavAstra backend server is reachable',
              variant: AccessibleButtonVariant.secondary,
              isBusy: isChecking,
              onPressed: () => controller.checkConnection(),
            ),
          ],
        ),
      ),
    );
  }

  String _connectedSubtitle() {
    final engine = controller.engineStatus?.engine ??
        controller.healthStatus?.engine ??
        'unknown';
    final strategy = controller.engineStatus?.dummyStrategy;
    final modeText = strategy != null ? '$engine ($strategy)' : engine;
    return 'Engine: $modeText • ${controller.baseUrl}';
  }
}
