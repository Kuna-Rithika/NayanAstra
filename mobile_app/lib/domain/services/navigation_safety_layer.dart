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
  unverifiedPerception,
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
      return _stop(
        SafetyWarningCode.perceptionStale,
        'Safety hold: waiting for perception data. Please stop.',
      );
    }

    // A dummy engine or metadata-only response must never authorize movement.
    if (proposedResponse.engine.trim().toLowerCase() != 'real' ||
        !proposedResponse.frameReceived ||
        !proposedResponse.perceptionVerified) {
      return _stop(
        SafetyWarningCode.unverifiedPerception,
        'Safety hold: verified camera perception is unavailable. Please stop.',
      );
    }

    // Missing, stale, or future perception timestamps are unsafe.
    if (lastPerceptionAt == null) {
      return _stop(
        SafetyWarningCode.perceptionStale,
        'Safety hold: camera perception timestamp is missing. Please stop.',
      );
    }

    final age = now.difference(lastPerceptionAt);
    if (age.isNegative || age > maxPerceptionAge) {
      return _stop(
        SafetyWarningCode.perceptionStale,
        'Safety hold: camera perception is outdated or invalid. Please stop.',
      );
    }

    // Also validate the timestamp supplied by the backend.
    final responseAge = now.difference(proposedResponse.timestamp);
    if (responseAge.isNegative || responseAge > maxPerceptionAge) {
      return _stop(
        SafetyWarningCode.perceptionStale,
        'Safety hold: the camera analysis result is outdated. Please stop.',
      );
    }

    if (!proposedResponse.confidence.isFinite ||
        proposedResponse.confidence < minReliableConfidence ||
        proposedResponse.confidence > 1.0) {
      return _stop(
        SafetyWarningCode.lowConfidence,
        'Path safety is uncertain. Please stop and check ahead carefully.',
      );
    }

    final nearestObstacleM = _nearestObstacleDistance(proposedResponse);

    if (nearestObstacleM != null &&
        nearestObstacleM <= criticalObstacleDistanceM) {
      return SafetyDecision(
        effectiveDirection: NavigationDirection.stop,
        isSafeToProceed: false,
        isOverridden:
            proposedResponse.direction != NavigationDirection.stop,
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
            : 'The navigation system recommends stopping. Please stop.',
      );
    }

    final poorGps = currentLocation?.accuracyM != null &&
        currentLocation!.accuracyM! > maxAcceptableGpsAccuracyM;

    return SafetyDecision(
      effectiveDirection: proposedResponse.direction,
      isSafeToProceed: true,
      isOverridden: false,
      warningCode:
          poorGps ? SafetyWarningCode.poorGpsAccuracy : SafetyWarningCode.none,
      reason: poorGps
          ? 'GPS accuracy is low right now; relying primarily on obstacle alerts.'
          : null,
    );
  }

  SafetyDecision _stop(SafetyWarningCode code, String reason) {
    return SafetyDecision(
      effectiveDirection: NavigationDirection.stop,
      isSafeToProceed: false,
      isOverridden: true,
      warningCode: code,
      reason: reason,
    );
  }

  double? _nearestObstacleDistance(NavigationResponse response) {
    final reportedDistance = response.distanceM;
    double? best = reportedDistance != null &&
            reportedDistance.isFinite &&
            reportedDistance >= 0
        ? reportedDistance
        : null;

    for (final obstacle in response.obstacles) {
      final distance = obstacle.distanceM;
      if (distance != null && distance.isFinite && distance >= 0) {
        if (best == null || distance < best) {
          best = distance;
        }
      }
    }

    return best;
  }
}
