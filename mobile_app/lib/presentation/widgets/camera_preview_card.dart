import 'package:flutter/material.dart';
import 'package:navastra_app/core/theme/design_tokens.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:navastra_app/presentation/widgets/accessible_button.dart';
import 'package:navastra_app/presentation/widgets/design_components.dart';

/// Polished live camera viewfinder with subtle corner framing and safe fallbacks.
class CameraPreviewCard extends StatelessWidget {
  const CameraPreviewCard({
    required this.controller,
    super.key,
  });

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final preview = controller.cameraPreviewWidget;

    if (controller.cameraEnabled && controller.cameraReady && preview != null) {
      final statusText = controller.isNavigating
          ? 'LIVE CAMERA • Sending every ${controller.pollIntervalSeconds}s'
          : 'Camera Ready (rear lens)';
      final activeColor = controller.isNavigating
          ? NavAstraTokens.success
          : NavAstraTokens.brandPrimary;

      return Semantics(
        label: statusText,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(NavAstraTokens.radiusLg),
          child: Container(
            height: 196,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(NavAstraTokens.radiusLg),
              border: Border.all(
                color: controller.isNavigating
                    ? NavAstraTokens.success.withValues(alpha: 0.85)
                    : NavAstraTokens.outlineStrong,
                width: 1.5,
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                FittedBox(
                  fit: BoxFit.cover,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(
                    width: 300,
                    height: 300 * (controller.cameraPreviewAspectRatio ?? (4 / 3)),
                    child: preview,
                  ),
                ),
                // Top gradient scrim for badge legibility over bright scenes.
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 60,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.58),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  top: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.68),
                      borderRadius:
                          BorderRadius.circular(NavAstraTokens.radiusPill),
                      border: Border.all(
                        color: activeColor.withValues(alpha: 0.65),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: activeColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          statusText,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final (icon, tone, title, message) = _fallbackContent();
    return StatusBanner(
      icon: icon,
      tone: tone,
      title: title,
      semanticPrefix: title,
      message: message,
      action: controller.cameraPermissionPermanentlyDenied
          ? AccessibleButton(
              label: 'Open App Settings',
              icon: Icons.settings_applications_rounded,
              variant: AccessibleButtonVariant.secondary,
              onPressed: () => controller.openAppPermissionSettings(),
            )
          : null,
    );
  }

  (IconData, StatusBannerTone, String, String) _fallbackContent() {
    if (!controller.cameraEnabled) {
      return (
        Icons.videocam_off_rounded,
        StatusBannerTone.info,
        'Camera Mode Off',
        'Using metadata-only /api/v1/navigate mode. Enable in Settings to send frames.',
      );
    }
    if (controller.isCameraInitializing) {
      return (
        Icons.camera_alt_rounded,
        StatusBannerTone.info,
        'Starting Camera...',
        'Preparing the rear camera for navigation frame capture.',
      );
    }
    return (
      Icons.no_photography_rounded,
      StatusBannerTone.warning,
      'Camera Unavailable (Fallback Active)',
      controller.cameraError ??
          'Using metadata-only /api/v1/navigate mode until a camera is ready.',
    );
  }
}
