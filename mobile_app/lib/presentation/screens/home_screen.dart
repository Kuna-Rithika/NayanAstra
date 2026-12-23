import 'package:flutter/material.dart';
import 'package:navastra_app/core/config/app_config.dart';
import 'package:navastra_app/core/theme/design_tokens.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:navastra_app/presentation/screens/navigation_screen.dart';
import 'package:navastra_app/presentation/screens/settings_screen.dart';
import 'package:navastra_app/presentation/widgets/accessible_button.dart';
import 'package:navastra_app/presentation/widgets/connection_status_card.dart';
import 'package:navastra_app/presentation/widgets/design_components.dart';
import 'package:navastra_app/presentation/widgets/navastra_logo.dart';
import 'package:navastra_app/presentation/widgets/voice_command_button.dart';
import 'package:provider/provider.dart';

/// Live voice-first companion card displaying greeting, listening state, and tap-to-talk orb.
class _VoiceCompanionBanner extends StatelessWidget {
  const _VoiceCompanionBanner({required this.controller});

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final state = controller.voiceSessionState;
    final isActive = controller.isListening ||
        state == VoiceSessionState.listeningForDestination ||
        state == VoiceSessionState.confirmingDestination ||
        state == VoiceSessionState.disambiguatingDestination;
    final headline = switch (state) {
      VoiceSessionState.listeningForDestination => 'Listening for Destination...',
      VoiceSessionState.resolvingDestination => 'Finding Destination...',
      VoiceSessionState.confirmingDestination => 'Confirm Destination',
      VoiceSessionState.disambiguatingDestination => 'Choose Matching Place',
      VoiceSessionState.preparingSensors => 'Starting Camera & GPS...',
      VoiceSessionState.calculatingRoute => 'Calculating Walking Route...',
      VoiceSessionState.arrived => 'Destination Reached',
      VoiceSessionState.paused => 'Navigation Paused',
      _ => 'Voice-First Companion',
    };
    final prompt = controller.assistantPrompt.isNotEmpty
        ? controller.assistantPrompt
        : 'Tap below or speak: "I want to go to Kommadi Bus Stand."';

    return Semantics(
      button: true,
      liveRegion: !controller.talkBackQuietMode,
      label: '$headline. $prompt',
      hint: 'Double tap to start voice destination assistant',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(NavAstraTokens.radiusLg),
          onTap: () => controller.startVoiceAssistantFlow(),
          child: AnimatedContainer(
            duration: NavAstraTokens.animMedium,
            padding: const EdgeInsets.all(NavAstraTokens.space16),
            decoration: BoxDecoration(
              color: isActive
                  ? NavAstraTokens.brandPrimarySoft
                  : NavAstraTokens.surfaceBase,
              borderRadius: BorderRadius.circular(NavAstraTokens.radiusLg),
              border: Border.all(
                color: isActive
                    ? NavAstraTokens.brandPrimary
                    : NavAstraTokens.outlineStrong,
                width: isActive ? 1.75 : 1,
              ),
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: NavAstraTokens.animFast,
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: isActive
                        ? NavAstraTokens.brandPrimary
                        : NavAstraTokens.surfaceTonal,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isActive ? Icons.graphic_eq_rounded : Icons.mic_rounded,
                    color: isActive
                        ? NavAstraTokens.onBrand
                        : NavAstraTokens.brandPrimary,
                    size: 28,
                  ),
                ),
                const SizedBox(width: NavAstraTokens.space16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        headline,
                        style: const TextStyle(
                          color: NavAstraTokens.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        prompt,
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
        ),
      ),
    );
  }
}

/// Polished Material 3 home dashboard focused on immediate, unmistakable action.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _handlePendingVoiceAction(
    BuildContext context,
    NavigationController controller,
  ) {
    final action = controller.pendingVoiceAction;
    if (action == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) {
        return;
      }
      final consumed = controller.consumePendingVoiceAction();
      if (consumed == PendingVoiceAction.openGuidance) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const NavigationScreen(),
          ),
        );
      } else if (consumed == PendingVoiceAction.openSettings) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const SettingsScreen(),
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<NavigationController>();
    _handlePendingVoiceAction(context, controller);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: NavAstraTokens.space16,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const NavAstraLogo(size: 32),
            const SizedBox(width: NavAstraTokens.space12),
            Semantics(
              header: true,
              child: const Text(AppConfig.appName),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: NavAstraTokens.space8),
            child: IconButton.filledTonal(
              tooltip: 'Open Server Settings',
              style: IconButton.styleFrom(
                backgroundColor: NavAstraTokens.surfaceElevated,
                foregroundColor: NavAstraTokens.textPrimary,
                minimumSize: const Size(
                  NavAstraTokens.touchMin,
                  NavAstraTokens.touchMin,
                ),
              ),
              icon: const Icon(Icons.tune_rounded, size: 22),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              },
            ),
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
              // Personalized welcome header
              Semantics(
                header: true,
                child: Text(
                  'NavAstra Assistant',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: NavAstraTokens.space4),
              const Text(
                'Ready to guide your walk safely.',
                style: TextStyle(
                  color: NavAstraTokens.textSecondary,
                  fontSize: 15,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: NavAstraTokens.space20),

              // Voice-first companion hero prompt
              _VoiceCompanionBanner(controller: controller),
              const SizedBox(height: NavAstraTokens.space16),

              // At-a-glance system readiness strip
              Wrap(
                spacing: NavAstraTokens.space8,
                runSpacing: NavAstraTokens.space8,
                children: [
                  ReadinessChip(
                    icon: controller.cameraEnabled
                        ? Icons.videocam_rounded
                        : Icons.videocam_off_rounded,
                    label: 'Camera',
                    statusLabel: controller.cameraEnabled ? 'On' : 'Off',
                    color: controller.cameraEnabled
                        ? NavAstraTokens.success
                        : NavAstraTokens.textMuted,
                    isActive: controller.cameraEnabled,
                  ),
                  ReadinessChip(
                    icon: controller.locationEnabled
                        ? Icons.location_on_rounded
                        : Icons.location_off_rounded,
                    label: 'GPS',
                    statusLabel: controller.locationEnabled ? 'On' : 'Off',
                    color: controller.locationEnabled
                        ? NavAstraTokens.brandPrimary
                        : NavAstraTokens.textMuted,
                    isActive: controller.locationEnabled,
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
              const SizedBox(height: NavAstraTokens.space24),

              // Hero primary action
              AccessibleButton(
                label: 'Start Navigation',
                icon: Icons.navigation_rounded,
                semanticHint:
                    'Opens the live guidance screen with camera, voice, and GPS',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const NavigationScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(height: NavAstraTokens.space12),

              // Prominent hands-free voice command entry point
              VoiceCommandButton(controller: controller),
              const SizedBox(height: NavAstraTokens.space24),

              // Backend status section
              const NavAstraSectionHeader(title: 'SYSTEM STATUS'),
              ConnectionStatusCard(controller: controller),
              const SizedBox(height: NavAstraTokens.space16),

              // Quick settings entry point
              AccessibleButton(
                label: 'Server Settings',
                icon: Icons.tune_rounded,
                semanticHint:
                    'Configure server address, language, speech speed, accessibility, and haptics',
                variant: AccessibleButtonVariant.secondary,
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(height: NavAstraTokens.space20),

              // Clean, concise accessibility tip
              Container(
                padding: const EdgeInsets.all(NavAstraTokens.space16),
                decoration: BoxDecoration(
                  color: NavAstraTokens.surfaceBase,
                  borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
                  border: Border.all(color: NavAstraTokens.outlineSubtle),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.accessibility_new_rounded,
                      color: NavAstraTokens.brandPrimary,
                      size: 22,
                    ),
                    const SizedBox(width: NavAstraTokens.space12),
                    Expanded(
                      child: Text(
                        'Say "Start navigation", "Where am I", "Telugu", or '
                        '"Stop" anytime using Voice Command.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: NavAstraTokens.space12),
            ],
          ),
        ),
      ),
    );
  }
}
