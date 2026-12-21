import 'package:flutter/material.dart';
import 'package:navastra_app/core/theme/accessible_theme.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:navastra_app/presentation/widgets/accessible_button.dart';

/// Displays live FastAPI backend reachability and a quick re-test button.
class ConnectionStatusCard extends StatelessWidget {
  const ConnectionStatusCard({
    required this.controller,
    super.key,
  });

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final (icon, color, title, subtitle) = switch (controller.connectionStatus) {
      ConnectionStateStatus.connected => (
          Icons.check_circle_rounded,
          AccessibleTheme.success,
          'Backend Connected',
          _connectedSubtitle(),
        ),
      ConnectionStateStatus.checking => (
          Icons.sync_rounded,
          AccessibleTheme.primary,
          'Checking Server...',
          controller.baseUrl,
        ),
      ConnectionStateStatus.disconnected => (
          Icons.error_rounded,
          const Color(0xFFF87171),
          'Backend Disconnected',
          controller.connectionError ?? 'Unable to reach ${controller.baseUrl}.',
        ),
      ConnectionStateStatus.unknown => (
          Icons.help_outline_rounded,
          AccessibleTheme.warning,
          'Not Checked Yet',
          controller.baseUrl,
        ),
    };

    final isChecking =
        controller.connectionStatus == ConnectionStateStatus.checking;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              label: '$title. $subtitle',
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, color: color, size: 32),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                color: color,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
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
