import 'dart:async';

import 'package:flutter/material.dart';
import 'package:navastra_app/core/theme/design_tokens.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:navastra_app/presentation/screens/settings_screen.dart';
import 'package:navastra_app/presentation/widgets/accessible_button.dart';
import 'package:navastra_app/presentation/widgets/camera_preview_card.dart';
import 'package:navastra_app/presentation/widgets/design_components.dart';
import 'package:navastra_app/presentation/widgets/direction_banner.dart';
import 'package:navastra_app/presentation/widgets/voice_command_button.dart';
import 'package:navastra_app/presentation/widgets/walking_navigation_card.dart';
import 'package:provider/provider.dart';

/// Professional live walking guidance screen prioritizing safety, clarity,
/// large targets, and zero-delay `STOP` visual dominance.
class NavigationScreen extends StatefulWidget {
  const NavigationScreen({super.key});

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen>
    with WidgetsBindingObserver {
  NavigationController? _controller;
  bool _isPreparingHardware = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_prepareHardware());
    });
  }

  /// Prepares camera and GPS sequentially so Android permission_handler never
  /// fires two concurrent permission dialogs (even across `resumed` events).
  Future<void> _prepareHardware() async {
    if (!mounted || _isPreparingHardware) {
      return;
    }
    _isPreparingHardware = true;
    try {
      final controller = _controller ?? context.read<NavigationController>();
      if (controller.cameraEnabled &&
          !controller.cameraReady &&
          !controller.cameraPermissionBlocked) {
        await controller.prepareCamera();
      }
      if (!mounted) {
        return;
      }
      if (controller.locationEnabled &&
          !controller.locationReady &&
          !controller.locationPermissionBlocked) {
        await controller.prepareLocation();
      }
    } finally {
      _isPreparingHardware = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller = context.read<NavigationController>();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller ?? context.read<NavigationController>();
    // Only stop/release on paused/detached — NOT `inactive`, which Android
    // triggers during runtime permission dialogs and transient overlays.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (!controller.isRequestingPermission) {
        controller.stopNavigation();
        unawaited(controller.releaseCamera());
        unawaited(controller.releaseLocation());
      }
    } else if (state == AppLifecycleState.resumed &&
        !controller.isRequestingPermission) {
      unawaited(_prepareHardware());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final controller = _controller;
    if (controller != null) {
      controller.stopNavigation(notify: false);
      unawaited(controller.releaseCamera(notify: false));
      unawaited(controller.releaseLocation(notify: false));
    }
    super.dispose();
  }

  void _handlePendingVoiceAction(
    BuildContext context,
    NavigationController controller,
  ) {
    final action = controller.pendingVoiceAction;
    if (action == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) {
        return;
      }
      final consumed = controller.consumePendingVoiceAction();
      // Ignore openGuidance when already on Live Guidance so it can't stay stale.
      if (consumed == PendingVoiceAction.openSettings) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const SettingsScreen(),
          ),
        );
        if (mounted) {
          unawaited(_prepareHardware());
        }
      }
    });
  }

  String _cameraModeLabel(NavigationController controller) {
    if (!controller.cameraEnabled) {
      return 'Off (metadata only)';
    }
    if (controller.cameraReady) {
      return 'Live rear camera';
    }
    return 'Unavailable (fallback)';
  }

  String _lastFrameLabel(NavigationController controller) {
    if (!controller.lastFrameSent || controller.lastFrameSizeBytes == null) {
      return 'None (metadata)';
    }
    final kb = controller.lastFrameSizeBytes! / 1024;
    return kb < 1
        ? '${controller.lastFrameSizeBytes} B'
        : '${kb.toStringAsFixed(1)} KB';
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<NavigationController>();
    _handlePendingVoiceAction(context, controller);

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          controller.stopNavigation();
          unawaited(controller.releaseCamera());
          unawaited(controller.releaseLocation());
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Semantics(
            header: true,
            child: const Text('Live Guidance'),
          ),
          actions: [
            IconButton(
              tooltip: 'Open Server Settings',
              icon: const Icon(Icons.tune_rounded),
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
                if (mounted) {
                  unawaited(_prepareHardware());
                }
              },
            ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: NavAstraTokens.space20,
              vertical: NavAstraTokens.space12,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Compact live sensor strip
                Wrap(
                  spacing: NavAstraTokens.space8,
                  runSpacing: NavAstraTokens.space8,
                  children: [
                    ReadinessChip(
                      icon: controller.cameraReady
                          ? Icons.videocam_rounded
                          : Icons.videocam_off_rounded,
                      label: 'Cam',
                      statusLabel: controller.cameraReady
                          ? 'Live'
                          : (controller.cameraEnabled ? 'Fallback' : 'Off'),
                      color: controller.cameraReady
                          ? NavAstraTokens.success
                          : NavAstraTokens.warning,
                      isActive: controller.cameraReady,
                    ),
                    ReadinessChip(
                      icon: controller.currentLocation != null
                          ? Icons.gps_fixed_rounded
                          : Icons.gps_not_fixed_rounded,
                      label: 'GPS',
                      statusLabel: controller.currentLocation != null
                          ? 'Lock'
                          : (controller.locationEnabled ? 'Wait' : 'Off'),
                      color: controller.currentLocation != null
                          ? NavAstraTokens.brandPrimary
                          : NavAstraTokens.warning,
                      isActive: controller.currentLocation != null,
                    ),
                    ReadinessChip(
                      icon: controller.ttsEnabled
                          ? Icons.volume_up_rounded
                          : Icons.volume_off_rounded,
                      label: 'Voice',
                      statusLabel: controller.ttsEnabled
                          ? controller.appLanguage.shortLabel
                          : 'Muted',
                      color: controller.ttsEnabled
                          ? NavAstraTokens.brandSecondary
                          : NavAstraTokens.textMuted,
                      isActive: controller.ttsEnabled,
                    ),
                  ],
                ),
                const SizedBox(height: NavAstraTokens.space16),

                // Dominant direction / emergency STOP HUD
                DirectionBanner(
                  response: controller.lastResponse,
                  isLoading: controller.isRequestInFlight,
                  language: controller.appLanguage,
                  announceLive: !controller.talkBackQuietMode,
                ),
                if (controller.lastSafetyDecision?.isOverridden == true &&
                    controller.lastSafetyDecision?.reason != null) ...[
                  const SizedBox(height: NavAstraTokens.space12),
                  StatusBanner(
                    icon: Icons.shield_rounded,
                    tone: StatusBannerTone.critical,
                    title: 'Safety Layer Override',
                    semanticPrefix: 'Safety alert',
                    liveRegion: !controller.talkBackQuietMode,
                    message: controller.lastSafetyDecision!.reason!,
                  ),
                ],
                const SizedBox(height: NavAstraTokens.space16),

                // Live rear camera viewfinder
                CameraPreviewCard(controller: controller),

                if (controller.ttsWarning != null) ...[
                  const SizedBox(height: NavAstraTokens.space12),
                  StatusBanner(
                    icon: Icons.record_voice_over_rounded,
                    tone: StatusBannerTone.warning,
                    semanticPrefix: 'Voice notice',
                    message: controller.ttsWarning!,
                  ),
                ],
                if (controller.navigationError != null) ...[
                  const SizedBox(height: NavAstraTokens.space12),
                  StatusBanner(
                    icon: Icons.warning_amber_rounded,
                    tone: StatusBannerTone.critical,
                    semanticPrefix: 'Error',
                    message: controller.navigationError!,
                  ),
                ],
                const SizedBox(height: NavAstraTokens.space20),

                // Primary guidance control / prominent STOP emergency button
                if (controller.voiceSessionState == VoiceSessionState.paused)
                  AccessibleButton(
                    label: 'Resume Guidance',
                    icon: Icons.play_arrow_rounded,
                    semanticHint: 'Resumes paused voice navigation guidance',
                    onPressed: () => controller.resumeNavigation(),
                  )
                else if (!controller.isNavigating)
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
                    icon: Icons.stop_circle_rounded,
                    semanticHint:
                        'Emergency stop: stops automatic navigation requests and speech immediately',
                    variant: AccessibleButtonVariant.danger,
                    onPressed: controller.stopNavigation,
                  ),
                const SizedBox(height: NavAstraTokens.space12),

                // Secondary controls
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
                const SizedBox(height: NavAstraTokens.space12),
                AccessibleButton(
                  label: 'Repeat Voice Instruction',
                  icon: Icons.volume_up_rounded,
                  semanticHint: 'Speaks the last navigation instruction again',
                  variant: AccessibleButtonVariant.secondary,
                  onPressed: controller.lastResponse == null
                      ? null
                      : () => controller.repeatLastInstruction(),
                ),
                const SizedBox(height: NavAstraTokens.space12),
                VoiceCommandButton(controller: controller),
                const SizedBox(height: NavAstraTokens.space24),

                // Walking navigation section
                const NavAstraSectionHeader(title: 'WALKING NAVIGATION'),
                WalkingNavigationCard(controller: controller),
                const SizedBox(height: NavAstraTokens.space24),

                // Clean session diagnostics card
                const NavAstraSectionHeader(title: 'SESSION DETAILS'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(NavAstraTokens.space16),
                    child: Column(
                      children: [
                        _DetailRow(
                          label: 'Auto refresh',
                          value: controller.isNavigating
                              ? 'ON (every ${controller.pollIntervalSeconds}s)'
                              : 'OFF',
                        ),
                        const Divider(height: 16),
                        _DetailRow(
                          label: 'Camera mode',
                          value: _cameraModeLabel(controller),
                        ),
                        const Divider(height: 16),
                        _DetailRow(
                          label: 'Last frame sent',
                          value: _lastFrameLabel(controller),
                        ),
                        const Divider(height: 16),
                        _DetailRow(
                          label: 'GPS location',
                          value: controller.currentLocation?.latitude != null
                              ? '${controller.currentLocation!.latitude!.toStringAsFixed(4)}, '
                                '${controller.currentLocation!.longitude!.toStringAsFixed(4)}'
                              : (controller.locationEnabled
                                  ? 'Waiting / unavailable'
                                  : 'Off'),
                        ),
                        const Divider(height: 16),
                        _DetailRow(
                          label: 'Walking route',
                          value: controller.activeRoute != null
                              ? '${controller.activeRoute!.destination.shortName} '
                                '(${controller.activeRoute!.formattedDistance})'
                              : 'None',
                        ),
                        const Divider(height: 16),
                        _DetailRow(
                          label: 'Voice output',
                          value: controller.ttsEnabled
                              ? 'Enabled (${controller.appLanguage.displayLabel})'
                              : 'Muted',
                        ),
                        const Divider(height: 16),
                        _DetailRow(
                          label: 'Directions received',
                          value: '${controller.stepCount}',
                        ),
                        const Divider(height: 16),
                        _DetailRow(
                          label: 'Haptic feedback',
                          value: controller.hapticsEnabled ? 'Enabled' : 'Off',
                        ),
                        const Divider(height: 16),
                        _DetailRow(
                          label: 'Server',
                          value: controller.baseUrl,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: NavAstraTokens.space16),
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: NavAstraTokens.textSecondary,
            fontSize: 14,
          ),
        ),
        const SizedBox(width: NavAstraTokens.space12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: NavAstraTokens.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
