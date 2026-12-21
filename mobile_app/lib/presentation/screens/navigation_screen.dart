import 'package:flutter/material.dart';
import 'package:navastra_app/core/theme/accessible_theme.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:navastra_app/presentation/widgets/accessible_button.dart';
import 'package:navastra_app/presentation/widgets/direction_banner.dart';
import 'package:provider/provider.dart';

/// Live guidance screen displaying high-contrast directions, voice, and haptics.
class NavigationScreen extends StatelessWidget {
  const NavigationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<NavigationController>();

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          controller.stopNavigation();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Semantics(
            header: true,
            child: const Text('Live Guidance'),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DirectionBanner(
                  response: controller.lastResponse,
                  isLoading: controller.isRequestInFlight,
                  language: controller.appLanguage,
                ),
                if (controller.ttsWarning != null) ...[
                  const SizedBox(height: 14),
                  Semantics(
                    liveRegion: true,
                    label: 'Voice notice: ${controller.ttsWarning}',
                    child: Card(
                      color: const Color(0xFF3B2B07),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(
                          color: AccessibleTheme.warning,
                          width: 1.5,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.record_voice_over_rounded,
                              color: AccessibleTheme.warning,
                              size: 24,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                controller.ttsWarning!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                if (controller.navigationError != null) ...[
                  const SizedBox(height: 16),
                  Semantics(
                    liveRegion: true,
                    label: 'Error: ${controller.navigationError}',
                    child: Card(
                      color: const Color(0xFF3F1315),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(
                          color: Color(0xFFF87171),
                          width: 2,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              color: Color(0xFFFCA5A5),
                              size: 28,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                controller.navigationError!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                if (!controller.isNavigating)
                  AccessibleButton(
                    label: 'Start Auto Guidance',
                    icon: Icons.play_arrow_rounded,
                    semanticHint:
                        'Requests directions automatically every ${controller.pollIntervalSeconds} seconds',
                    onPressed: () => controller.startNavigation(),
                  )
                else
                  AccessibleButton(
                    label: 'Stop Guidance',
                    icon: Icons.stop_rounded,
                    semanticHint:
                        'Stops automatic navigation requests and speech immediately',
                    variant: AccessibleButtonVariant.danger,
                    onPressed: controller.stopNavigation,
                  ),
                const SizedBox(height: 14),
                AccessibleButton(
                  label: controller.isRequestInFlight
                      ? 'Fetching Direction...'
                      : 'Get Next Direction',
                  icon: Icons.skip_next_rounded,
                  semanticHint: 'Requests one direction from the backend right now',
                  variant: AccessibleButtonVariant.secondary,
                  isBusy: controller.isRequestInFlight,
                  onPressed: controller.isNavigating
                      ? null
                      : () => controller.fetchNextDirection(forceSpeak: true),
                ),
                const SizedBox(height: 12),
                AccessibleButton(
                  label: 'Repeat Voice Instruction',
                  icon: Icons.volume_up_rounded,
                  semanticHint: 'Speaks the last navigation instruction again',
                  variant: AccessibleButtonVariant.secondary,
                  onPressed: controller.lastResponse == null
                      ? null
                      : () => controller.repeatLastInstruction(),
                ),
                const SizedBox(height: 22),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Session Details',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        _DetailRow(
                          label: 'Auto refresh',
                          value: controller.isNavigating
                              ? 'ON (every ${controller.pollIntervalSeconds}s)'
                              : 'OFF',
                        ),
                        _DetailRow(
                          label: 'Voice output',
                          value: controller.ttsEnabled
                              ? 'Enabled (${controller.appLanguage.displayLabel})'
                              : 'Muted',
                        ),
                        _DetailRow(
                          label: 'Directions received',
                          value: '${controller.stepCount}',
                        ),
                        _DetailRow(
                          label: 'Haptic feedback',
                          value: controller.hapticsEnabled ? 'Enabled' : 'Off',
                        ),
                        _DetailRow(
                          label: 'Server',
                          value: controller.baseUrl,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label: ',
            style: const TextStyle(
              color: AccessibleTheme.textSecondary,
              fontSize: 15,
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: AccessibleTheme.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
