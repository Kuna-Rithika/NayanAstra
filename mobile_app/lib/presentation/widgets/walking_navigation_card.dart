import 'package:flutter/material.dart';
import 'package:navastra_app/core/theme/design_tokens.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:navastra_app/presentation/widgets/accessible_button.dart';
import 'package:navastra_app/presentation/widgets/design_components.dart';

/// Google Maps-inspired pedestrian GPS & free OpenStreetMap walking card.
///
/// Positioned below the dominant obstacle HUD so urgent `STOP` / `FORWARD`
/// alerts always remain immediately visible and unobstructed.
class WalkingNavigationCard extends StatefulWidget {
  const WalkingNavigationCard({
    required this.controller,
    super.key,
  });

  final NavigationController controller;

  @override
  State<WalkingNavigationCard> createState() => _WalkingNavigationCardState();
}

class _WalkingNavigationCardState extends State<WalkingNavigationCard> {
  final TextEditingController _queryController = TextEditingController();

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  String _gpsSummary(NavigationController controller) {
    if (!controller.locationEnabled) {
      return 'GPS disabled in Settings';
    }
    final loc = controller.currentLocation;
    if (loc != null && loc.latitude != null && loc.longitude != null) {
      final coords =
          '${loc.latitude!.toStringAsFixed(4)}, ${loc.longitude!.toStringAsFixed(4)}';
      if (controller.currentAddress != null) {
        return '${controller.currentAddress} ($coords)';
      }
      return 'GPS lock: $coords';
    }
    return controller.locationError ?? 'Waiting for GPS fix...';
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final route = controller.activeRoute;
    final nextStep = route?.nextStep;
    final hasFix = controller.currentLocation != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(NavAstraTokens.space16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SettingsIconBadge(
                  icon: hasFix
                      ? Icons.gps_fixed_rounded
                      : Icons.gps_not_fixed_rounded,
                  color: hasFix
                      ? NavAstraTokens.success
                      : NavAstraTokens.warning,
                ),
                const SizedBox(width: NavAstraTokens.space12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'GPS & Walking Route (OpenStreetMap)',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Semantics(
                        liveRegion: !controller.talkBackQuietMode,
                        label: 'Location status: ${_gpsSummary(controller)}',
                        child: Text(
                          _gpsSummary(controller),
                          style: const TextStyle(
                            color: NavAstraTokens.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (controller.locationPermissionPermanentlyDenied) ...[
              const SizedBox(height: NavAstraTokens.space12),
              AccessibleButton(
                label: 'Open App Settings',
                icon: Icons.settings_applications_rounded,
                variant: AccessibleButtonVariant.secondary,
                onPressed: () => controller.openAppPermissionSettings(),
              ),
            ],
            const SizedBox(height: NavAstraTokens.space12),
            AccessibleButton(
              label: 'Where Am I?',
              icon: Icons.my_location_rounded,
              semanticHint:
                  'Speaks your current street address or GPS coordinates',
              variant: AccessibleButtonVariant.secondary,
              onPressed: () => controller.announceCurrentLocation(),
            ),
            if (controller.locationEnabled) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: NavAstraTokens.space16),
                child: Divider(),
              ),
              TextField(
                controller: _queryController,
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 15),
                decoration: const InputDecoration(
                  labelText: 'Destination (OpenStreetMap)',
                  hintText: 'e.g., City Hospital, Bus Stand',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onSubmitted: (value) => controller.searchDestination(value),
              ),
              const SizedBox(height: NavAstraTokens.space12),
              AccessibleButton(
                label: controller.isSearchingDestination
                    ? 'Searching...'
                    : (controller.isLoadingRoute
                        ? 'Loading Route...'
                        : 'Find Walking Route'),
                icon: Icons.directions_walk_rounded,
                semanticHint:
                    'Searches free OpenStreetMap places for a walking route',
                variant: AccessibleButtonVariant.tonal,
                isBusy: controller.isSearchingDestination ||
                    controller.isLoadingRoute,
                onPressed: () =>
                    controller.searchDestination(_queryController.text),
              ),
              if (controller.destinationError != null) ...[
                const SizedBox(height: NavAstraTokens.space12),
                StatusBanner(
                  icon: Icons.info_outline_rounded,
                  tone: StatusBannerTone.warning,
                  liveRegion: !controller.talkBackQuietMode,
                  semanticPrefix: 'Destination notice',
                  message: controller.destinationError!,
                ),
              ],
              if (controller.searchResults.isNotEmpty) ...[
                const SizedBox(height: NavAstraTokens.space12),
                Container(
                  decoration: BoxDecoration(
                    color: NavAstraTokens.surfaceElevated,
                    borderRadius:
                        BorderRadius.circular(NavAstraTokens.radiusMd),
                    border: Border.all(
                      color: NavAstraTokens.outlineSubtle,
                      width: 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < controller.searchResults.length; i++) ...[
                        if (i > 0) const Divider(indent: 48),
                        InkWell(
                          borderRadius:
                              BorderRadius.circular(NavAstraTokens.radiusMd),
                          onTap: controller.isLoadingRoute
                              ? null
                              : () => controller
                                  .selectDestination(controller.searchResults[i]),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: NavAstraTokens.space12,
                              vertical: NavAstraTokens.space12,
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.place_rounded,
                                  color: NavAstraTokens.brandPrimary,
                                  size: 22,
                                ),
                                const SizedBox(width: NavAstraTokens.space12),
                                Expanded(
                                  child: Text(
                                    controller.searchResults[i].displayName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: NavAstraTokens.textPrimary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  color: NavAstraTokens.textMuted,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (route != null) ...[
                const SizedBox(height: NavAstraTokens.space12),
                Container(
                  padding: const EdgeInsets.all(NavAstraTokens.space16),
                  decoration: BoxDecoration(
                    color: NavAstraTokens.surfaceTonal,
                    borderRadius:
                        BorderRadius.circular(NavAstraTokens.radiusMd),
                    border: Border.all(
                      color: NavAstraTokens.brandPrimary.withValues(alpha: 0.6),
                      width: 1.25,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.directions_walk_rounded,
                            color: NavAstraTokens.brandPrimary,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${route.destination.shortName} • '
                              '${route.formattedDistance} (${route.formattedDuration})',
                              style: const TextStyle(
                                color: NavAstraTokens.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (nextStep != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Next: ${nextStep.localizedInstruction(controller.appLanguage)}',
                          style: const TextStyle(
                            color: NavAstraTokens.textSecondary,
                            fontSize: 14,
                            height: 1.35,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: controller.clearWalkingRoute,
                          icon: const Icon(Icons.close_rounded, size: 18),
                          label: const Text('Clear Route'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
