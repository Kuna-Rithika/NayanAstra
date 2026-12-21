import 'package:flutter/material.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/theme/accessible_theme.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';

/// High-contrast live direction banner using color + large icon + bold word.
///
/// Uses `Semantics(liveRegion: true)` so TalkBack announces updates immediately.
class DirectionBanner extends StatelessWidget {
  const DirectionBanner({
    required this.response,
    required this.isLoading,
    this.language = AppLanguage.english,
    super.key,
  });

  final NavigationResponse? response;
  final bool isLoading;
  final AppLanguage language;

  @override
  Widget build(BuildContext context) {
    if (response == null) {
      return Semantics(
        liveRegion: true,
        label: isLoading
            ? 'Requesting navigation direction from server.'
            : 'Ready to navigate. Press Start Guidance or Get Next Direction.',
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
            child: Column(
              children: [
                if (isLoading)
                  const SizedBox(
                    width: 56,
                    height: 56,
                    child: CircularProgressIndicator(strokeWidth: 4),
                  )
                else
                  const Icon(
                    Icons.explore_rounded,
                    size: 72,
                    color: AccessibleTheme.primary,
                  ),
                const SizedBox(height: 18),
                Text(
                  isLoading ? 'CONNECTING...' : 'READY',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.displaySmall,
                ),
                const SizedBox(height: 10),
                Text(
                  isLoading
                      ? 'Waiting for the first direction from the backend.'
                      : 'Press Start Auto Guidance or Get Next Direction below.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AccessibleTheme.textSecondary,
                      ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final current = response!;
    final dir = current.direction;
    final localizedInstruction = language.instructionFor(current);
    final confidencePercent = (current.confidence * 100).round();
    final semanticSummary = StringBuffer()
      ..write('${dir.displayLabel}. ')
      ..write(localizedInstruction);
    if (current.obstacles.isNotEmpty) {
      final described = current.obstacles.map((obstacle) {
        final name = obstacle.label.replaceAll('_', ' ');
        final dist = obstacle.distanceM != null
            ? ' at ${obstacle.distanceM!.toStringAsFixed(1)} meters'
            : '';
        return '$name$dist';
      }).join(', ');
      semanticSummary.write(' Obstacles: $described.');
    } else if (current.distanceM != null) {
      semanticSummary.write(
        ' Obstacle distance ${current.distanceM!.toStringAsFixed(1)} meters.',
      );
    }

    return Semantics(
      liveRegion: true,
      label: semanticSummary.toString(),
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
        decoration: BoxDecoration(
          color: dir.backgroundColor,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: dir.accentColor, width: 3.5),
        ),
        child: Column(
          children: [
            Icon(
              dir.icon,
              size: 88,
              color: dir.accentColor,
            ),
            const SizedBox(height: 12),
            Text(
              dir.displayLabel,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontSize: 40,
                    color: Colors.white,
                    letterSpacing: 1.5,
                  ),
            ),
            const SizedBox(height: 12),
            Text(
              localizedInstruction,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
            ),
            if (current.obstacles.isNotEmpty) ...[
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: current.obstacles.map((obstacle) {
                  final dist = obstacle.distanceM != null
                      ? ' • ${obstacle.distanceM!.toStringAsFixed(1)} m'
                      : '';
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: dir.accentColor, width: 1.5),
                    ),
                    child: Text(
                      '${obstacle.label}$dist',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 18),
            Text(
              'Confidence: $confidencePercent% • Engine: ${current.engine} • ${language.shortLabel}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
