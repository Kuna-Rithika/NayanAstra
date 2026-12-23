import 'package:navastra_app/core/constants/navigation_direction.dart';
import 'package:navastra_app/domain/models/location_data.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';

/// Machine-readable reason why the safety layer modified or blocked an action.
enum SafetyWarningCode {
  none,
  criticalObstacle,
  perceptionStale,
  backendOffline,
  lowConfidence,
  poorGpsAccuracy,
}

/// Result returned by [NavigationSafetyLayer.evaluate].
class SafetyDecision {
  const SafetyDecision({
    required this.effectiveDirection,
    required this.isSafeToProceed,
    required this.isOverridden,
    required this.warningCode,
    this.reason,
  });

  final NavigationDirection effectiveDirection;
  final bool isSafeToProceed;
  final bool isOverridden;
  final SafetyWarningCode warningCode;
  final String? reason;
}

/// Independent safety validator standing between AI/GPS and the user.
///
/// Core safety invariants:
/// 1. GPS route instructions can **never** override an immediate obstacle `STOP`.
/// 2. If perception is stale, missing, offline, or low-confidence, NavAstra
///    **never** invents `"Move forward"` — it instructs the user to stop/hold.
/// 3. NavAstra assists orientation only and does **not** replace a white cane.
class NavigationSafetyLayer {
  const NavigationSafetyLayer({
    this.criticalObstacleDistanceM = 1.5,
    this.minReliableConfidence = 0.50,
    this.maxPerceptionAge = const Duration(seconds: 6),
    this.maxAcceptableGpsAccuracyM = 40.0,
  });

  final double criticalObstacleDistanceM;
  final double minReliableConfidence;
  final Duration maxPerceptionAge;
  final double maxAcceptableGpsAccuracyM;

  /// Validates [proposedResponse] independently of GPS routing.
  SafetyDecision evaluate({
    required NavigationResponse? proposedResponse,
    required bool backendConnected,
    required DateTime now,
    DateTime? lastPerceptionAt,
    LocationData? currentLocation,
  }) {
    if (!backendConnected) {
      return const SafetyDecision(
        effectiveDirection: NavigationDirection.stop,
        isSafeToProceed: false,
        isOverridden: true,
        warningCode: SafetyWarningCode.backendOffline,
        reason:
            'Safety hold: backend perception is offline. Please stop and use your white cane or seek assistance.',
      );
    }

    if (proposedResponse == null) {
      return const SafetyDecision(
        effectiveDirection: NavigationDirection.stop,
        isSafeToProceed: false,
        isOverridden: true,
        warningCode: SafetyWarningCode.perceptionStale,
        reason:
            'Safety hold: waiting for verified perception data. Please pause.',
      );
    }

    final age = lastPerceptionAt != null
        ? now.difference(lastPerceptionAt)
        : Duration.zero;
    if (age > maxPerceptionAge) {
      return const SafetyDecision(
        effectiveDirection: NavigationDirection.stop,
        isSafeToProceed: false,
        isOverridden: true,
        warningCode: SafetyWarningCode.perceptionStale,
        reason:
            'Safety hold: camera perception is outdated. Please stop until live guidance resumes.',
      );
    }

    // Critical obstacle distance always forces STOP regardless of proposed action.
    final nearestObstacleM = _nearestObstacleDistance(proposedResponse);
    if (nearestObstacleM != null &&
        nearestObstacleM <= criticalObstacleDistanceM) {
      return SafetyDecision(
        effectiveDirection: NavigationDirection.stop,
        isSafeToProceed: false,
        isOverridden: proposedResponse.direction != NavigationDirection.stop,
        warningCode: SafetyWarningCode.criticalObstacle,
        reason:
            'An obstacle is detected ahead, ${nearestObstacleM.toStringAsFixed(1)} metres. Please stop.',
      );
    }

    if (proposedResponse.direction == NavigationDirection.stop) {
      return SafetyDecision(
        effectiveDirection: NavigationDirection.stop,
        isSafeToProceed: false,
        isOverridden: false,
        warningCode: SafetyWarningCode.criticalObstacle,
        reason: nearestObstacleM != null
            ? 'An obstacle is detected ahead, ${nearestObstacleM.toStringAsFixed(1)} metres. Please stop.'
            : 'An obstacle is detected ahead. Please stop.',
      );
    }

    if (!proposedResponse.confidence.isFinite ||
        proposedResponse.confidence < minReliableConfidence) {
      return const SafetyDecision(
        effectiveDirection: NavigationDirection.stop,
        isSafeToProceed: false,
        isOverridden: true,
        warningCode: SafetyWarningCode.lowConfidence,
        reason:
            'Path safety is uncertain. Please stop and check ahead carefully.',
      );
    }

    final poorGps = currentLocation?.accuracyM != null &&
        currentLocation!.accuracyM! > maxAcceptableGpsAccuracyM;
    return SafetyDecision(
      effectiveDirection: proposedResponse.direction,
      isSafeToProceed: true,
      isOverridden: false,
      warningCode: poorGps
          ? SafetyWarningCode.poorGpsAccuracy
          : SafetyWarningCode.none,
      reason: poorGps
          ? 'GPS accuracy is low right now; relying primarily on obstacle alerts.'
          : null,
    );
  }

  double? _nearestObstacleDistance(NavigationResponse response) {
    double? best = response.distanceM;
    for (final obstacle in response.obstacles) {
      final d = obstacle.distanceM;
      if (d != null && d.isFinite && d >= 0) {
        if (best == null || d < best) {
          best = d;
        }
      }
    }
    return best;
  }
}
