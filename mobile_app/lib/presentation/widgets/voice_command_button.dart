import 'package:flutter/material.dart';
import 'package:navastra_app/core/theme/design_tokens.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:navastra_app/presentation/widgets/accessible_button.dart';
import 'package:navastra_app/presentation/widgets/design_components.dart';

/// Accessible microphone control displaying live transcript, command chip, and warnings.
class VoiceCommandButton extends StatelessWidget {
  const VoiceCommandButton({
    required this.controller,
    super.key,
  });

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final isListening = controller.isListening;
    final warning = controller.sttWarning;
    final transcript = controller.lastRecognizedText;
    final lastCommand = controller.lastVoiceCommand;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AccessibleButton(
          label: isListening
              ? 'Listening... Tap to Stop'
              : 'Voice Command (${controller.appLanguage.shortLabel})',
          icon: isListening ? Icons.mic_off_rounded : Icons.mic_rounded,
          semanticHint: isListening
              ? 'Stops microphone listening'
              : 'Say start navigation, stop, repeat, next, where am I, Telugu, English, or help',
          variant: isListening
              ? AccessibleButtonVariant.danger
              : AccessibleButtonVariant.tonal,
          onPressed: () {
            if (isListening) {
              controller.stopListening();
            } else {
              controller.startListening();
            }
          },
        ),
        if (isListening || transcript.isNotEmpty || lastCommand != null) ...[
          const SizedBox(height: NavAstraTokens.space8),
          Semantics(
            liveRegion: true,
            label: isListening
                ? (transcript.isEmpty
                    ? 'Listening for voice command.'
                    : 'Heard: $transcript')
                : 'Last voice command: ${lastCommand?.label ?? transcript}',
            child: Container(
              padding: const EdgeInsets.all(NavAstraTokens.space12),
              decoration: BoxDecoration(
                color: isListening
                    ? NavAstraTokens.criticalSurface
                    : NavAstraTokens.surfaceBase,
                borderRadius: BorderRadius.circular(NavAstraTokens.radiusMd),
                border: Border.all(
                  color: isListening
                      ? NavAstraTokens.critical.withValues(alpha: 0.7)
                      : NavAstraTokens.outlineSubtle,
                  width: 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isListening
                            ? Icons.graphic_eq_rounded
                            : Icons.record_voice_over_rounded,
                        color: isListening
                            ? NavAstraTokens.criticalBright
                            : NavAstraTokens.brandPrimary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isListening
                              ? 'Listening (${controller.appLanguage.displayLabel})...'
                              : 'Last command: ${lastCommand?.label ?? '—'}',
                          style: const TextStyle(
                            color: NavAstraTokens.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (transcript.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '“$transcript”',
                      style: const TextStyle(
                        color: NavAstraTokens.textSecondary,
                        fontSize: 14,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        if (warning != null) ...[
          const SizedBox(height: NavAstraTokens.space8),
          StatusBanner(
            icon: Icons.mic_off_rounded,
            tone: StatusBannerTone.warning,
            semanticPrefix: 'Voice input notice',
            message: warning,
            action: controller.micPermissionPermanentlyDenied
                ? AccessibleButton(
                    label: 'Open App Settings',
                    icon: Icons.settings_applications_rounded,
                    variant: AccessibleButtonVariant.secondary,
                    onPressed: () => controller.openAppPermissionSettings(),
                  )
                : null,
          ),
        ],
      ],
    );
  }
}
