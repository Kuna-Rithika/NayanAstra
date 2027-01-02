import 'package:flutter/material.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/constants/navigation_direction.dart';
import 'package:navastra_app/core/theme/design_tokens.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';
import 'package:navastra_app/domain/services/navigation_safety_layer.dart';

/// Primary navigation HUD combining color + distinct icon + bold command word.
///
/// Safety rule: `STOP` renders instantaneously with zero transition delay and
/// unmistakable emergency framing so visually impaired users notice hazards immediately.
class DirectionBanner extends StatelessWidget {
  const DirectionBanner({
    required this.response,
    required this.isLoading,
    this.language = AppLanguage.english,
    this.announceLive = true,
    this.safetyDecision,
    super.key,
  });

  final NavigationResponse? response;
  final bool isLoading;
  final AppLanguage language;

  /// When `false` (TalkBack-quiet mode), keeps semantics readable on swipe
  /// without auto-interrupting `flutter_tts` with a second screen-reader voice.
  final bool announceLive;
  final SafetyDecision? safetyDecision;

  @override
  Widget build(BuildContext context) {
    if (response == null &&
        safetyDecision != null &&
        !safetyDecision!.isSafeToProceed) {
      final reason =
          safetyDecision!.reason ?? 'Safety hold active. Please stop.';
      return Semantics(
        liveRegion: announceLive,
        label: 'Emergency safety alert. STOP. $reason',
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(NavAstraTokens.space24),
          decoration: BoxDecoration(
            color: NavigationDirection.stop.backgroundColor,
            borderRadius: BorderRadius.circular(NavAstraTokens.radiusXl),
            border: Border.all(
              color: NavigationDirection.stop.accentColor,
              width: 4,
            ),
          ),
          child: Column(
            children: [
              Icon(
                Icons.warning_rounded,
                size: 64,
                color: NavigationDirection.stop.accentColor,
              ),
              const SizedBox(height: NavAstraTokens.space12),
              Text(
                'STOP',
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  color: Colors.white,
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: NavAstraTokens.space8),
              Text(
                reason,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: Colors.white, height: 1.35),
              ),
            ],
          ),
        ),
      );
    }

    if (response == null) {
      return Semantics(
        liveRegion: announceLive,
        label: isLoading
            ? 'Requesting navigation direction from server.'
            : 'Ready to navigate. Press Start Guidance or Get Next Direction.',
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: NavAstraTokens.space24,
            vertical: NavAstraTokens.space32,
          ),
          decoration: BoxDecoration(
            color: NavAstraTokens.surfaceBase,
            borderRadius: BorderRadius.circular(NavAstraTokens.radiusXl),
            border: Border.all(
              color: isLoading
                  ? NavAstraTokens.brandPrimary.withValues(alpha: 0.6)
                  : NavAstraTokens.outlineSubtle,
              width: 1.25,
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: const BoxDecoration(
                  color: NavAstraTokens.surfaceTonal,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: isLoading
                      ? const SizedBox(
                          width: 40,
                          height: 40,
                          child: CircularProgressIndicator(strokeWidth: 3.5),
                        )
                      : const Icon(
                          Icons.explore_rounded,
                          size: 46,
                          color: NavAstraTokens.brandPrimary,
                        ),
                ),
              ),
              const SizedBox(height: NavAstraTokens.space20),
              Text(
                isLoading ? 'CONNECTING...' : 'READY',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.displaySmall
                    ?.copyWith(letterSpacing: 1.2),
              ),
              const SizedBox(height: NavAstraTokens.space8),
              Text(
                isLoading
                    ? 'Waiting for the first direction from the backend.'
                    : 'Press Start Auto Guidance or Get Next Direction below.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      );
    }

    final current = response!;
    final dir = safetyDecision?.effectiveDirection ?? current.direction;
    final isStop = dir == NavigationDirection.stop;
    final isSafetyOverride = safetyDecision?.isOverridden == true;
    final localizedInstruction = isSafetyOverride
        ? (safetyDecision?.reason ?? 'Safety hold active. Please stop.')
        : language.instructionFor(current);
    final confidencePercent = (current.confidence * 100).round();

    final semanticSummary = StringBuffer()
      ..write(isStop ? 'Emergency alert! ' : '')
      ..write('${dir.displayLabel}. ')
      ..write(localizedInstruction);
    if (!isSafetyOverride && current.obstacles.isNotEmpty) {
      final described = current.obstacles
          .map((obstacle) {
            final name = obstacle.label.replaceAll('_', ' ');
            final dist = obstacle.distanceM != null
                ? ' at ${obstacle.distanceM!.toStringAsFixed(1)} meters'
                : '';
            return '$name$dist';
          })
          .join(', ');
      semanticSummary.write(' Obstacles: $described.');
    } else if (!isSafetyOverride && current.distanceM != null) {
      semanticSummary.write(
        ' Obstacle distance ${current.distanceM!.toStringAsFixed(1)} meters.',
      );
    }

    final content = Container(
      key: ValueKey<String>(
        '${dir.apiValue}-${current.timestamp.millisecondsSinceEpoch}',
      ),
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: NavAstraTokens.space20,
        vertical: isStop ? NavAstraTokens.space24 : NavAstraTokens.space24,
      ),
      decoration: BoxDecoration(
        color: dir.backgroundColor,
        borderRadius: BorderRadius.circular(NavAstraTokens.radiusXl),
        border: Border.all(color: dir.accentColor, width: isStop ? 4 : 2.5),
        boxShadow: [
          BoxShadow(
            color: dir.accentColor.withValues(alpha: isStop ? 0.28 : 0.14),
            blurRadius: isStop ? 24 : 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          if (isStop) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(NavAstraTokens.radiusPill),
                border: Border.all(color: dir.accentColor, width: 1),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'SAFETY ALERT',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: NavAstraTokens.space12),
          ],
          Container(
            width: isStop ? 96 : 86,
            height: isStop ? 96 : 86,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.25),
              shape: BoxShape.circle,
              border: Border.all(
                color: dir.accentColor.withValues(alpha: 0.8),
                width: 2,
              ),
            ),
            child: Icon(
              dir.icon,
              size: isStop ? 56 : 52,
              color: dir.accentColor,
            ),
          ),
          const SizedBox(height: NavAstraTokens.space12),
          Text(
            dir.displayLabel,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
              fontSize: isStop ? 44 : 38,
              color: Colors.white,
              letterSpacing: 2.0,
            ),
          ),
          const SizedBox(height: NavAstraTokens.space8),
          Text(
            localizedInstruction,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w500,
              height: 1.35,
            ),
          ),
          if (!isSafetyOverride && current.obstacles.isNotEmpty) ...[
            const SizedBox(height: NavAstraTokens.space16),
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
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.42),
                    borderRadius: BorderRadius.circular(
                      NavAstraTokens.radiusPill,
                    ),
                    border: Border.all(color: dir.accentColor, width: 1.25),
                  ),
                  child: Text(
                    '${obstacle.label}$dist',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
          if (!isSafetyOverride) ...[
            const SizedBox(height: NavAstraTokens.space16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(NavAstraTokens.radiusPill),
              ),
              child: Text(
                'Confidence: $confidencePercent% • Engine: ${current.engine} • ${language.shortLabel}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return Semantics(
      liveRegion: announceLive,
      label: semanticSummary.toString(),
      excludeSemantics: true,
      // Safety guarantee: STOP appears instantly with zero fade delay.
      child: isStop
          ? content
          : AnimatedSwitcher(duration: NavAstraTokens.animFast, child: content),
    );
  }
}
