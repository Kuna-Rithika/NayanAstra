import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/constants/navigation_direction.dart';
import 'package:navastra_app/domain/models/location_data.dart';
import 'package:navastra_app/domain/models/walking_route.dart';
import 'package:navastra_app/domain/services/navigation_safety_layer.dart';

/// Composes natural, honest spoken instructions fusing:
/// 1. Safety-validated AI local direction (highest priority)
/// 2. GPS walking route context (next turn, distance remaining, arrival)
///
/// Never invents unreliable distance estimates when measurements are unavailable.
class GuidanceComposer {
  const GuidanceComposer._();

  static String composeSpokenGuidance({
    required SafetyDecision safety,
    required AppLanguage language,
    WalkingRoute? route,
    LocationData? location,
    bool approachingTurn = false,
    bool arrived = false,
  }) {
    if (arrived && route != null) {
      return language == AppLanguage.telugu
          ? 'మీరు ${route.destination.shortName} చేరుకున్నారు.'
          : 'You have reached ${route.destination.shortName}.';
    }

    // Immediate STOP / safety holds ALWAYS override GPS turn instructions.
    if (!safety.isSafeToProceed ||
        safety.effectiveDirection == NavigationDirection.stop) {
      if (language == AppLanguage.telugu) {
        return switch (safety.warningCode) {
          SafetyWarningCode.backendOffline =>
            'భద్రతా హెచ్చరిక: సర్వర్ అందుబాటులో లేదు. దయచేసి ఆగండి.',
          SafetyWarningCode.perceptionStale =>
            'భద్రతా హెచ్చరిక: కెమెరా సమాచారం ఆలస్యమవుతోంది. దయచేసి ఆగండి.',
          SafetyWarningCode.lowConfidence =>
            'దారి స్పష్టంగా లేదు. దయచేసి ఆగి జాగ్రత్తగా పరిశీలించండి.',
          _ => 'ముందు అడ్డంకి గుర్తించబడింది. దయచేసి ఆగండి.',
        };
      }
      return safety.reason ?? 'An obstacle is detected ahead. Please stop.';
    }

    final dir = safety.effectiveDirection;
    String base;
    if (language == AppLanguage.telugu) {
      base = switch (dir) {
        NavigationDirection.forward => 'ముందుకు జాగ్రత్తగా కొనసాగండి.',
        NavigationDirection.left => 'కొద్దిగా ఎడమవైపు తిరగండి.',
        NavigationDirection.right => 'కొద్దిగా కుడివైపు తిరగండి.',
        NavigationDirection.stop => 'ముందు అడ్డంకి ఉంది. దయచేసి ఆగండి.',
      };
    } else {
      base = switch (dir) {
        NavigationDirection.forward => 'Continue forward.',
        NavigationDirection.left => 'Move slightly towards your left.',
        NavigationDirection.right => 'Move slightly towards your right.',
        NavigationDirection.stop => 'An obstacle is detected ahead. Please stop.',
      };
    }

    // Only append GPS route context when moving forward safely.
    if (dir == NavigationDirection.forward &&
        route != null &&
        location?.latitude != null &&
        location?.longitude != null) {
      final remaining =
          route.remainingDistanceMeters(location!.latitude!, location.longitude!);
      if (remaining <= 40 && remaining > 18) {
        return language == AppLanguage.telugu
            ? '$base మీ గమ్యం దగ్గరలో ఉంది.'
            : '$base Your destination is nearby.';
      }
      if (approachingTurn) {
        final next = route.activeStepFor(location.latitude!, location.longitude!);
        if (next != null) {
          final rounded = (next.distanceM / 5).round() * 5;
          if (rounded >= 10) {
            return language == AppLanguage.telugu
                ? '$base సుమారు $rounded మీటర్లలో తదుపరి మలుపు ఉంది.'
                : '$base Walk forward for approximately $rounded metres. The next turn is approaching.';
          }
          return language == AppLanguage.telugu
              ? '$base తదుపరి మలుపు దగ్గరలో ఉంది.'
              : '$base The next turn is approaching.';
        }
      }
    }

    return base;
  }

  /// Friendly distance summary for `"How far is my destination?"`.
  static String formatRemainingDistance({
    required WalkingRoute route,
    required LocationData location,
    required AppLanguage language,
  }) {
    final meters =
        route.remainingDistanceMeters(location.latitude!, location.longitude!);
    if (meters <= 18) {
      return language == AppLanguage.telugu
          ? 'మీరు ${route.destination.shortName} వద్ద ఉన్నారు.'
          : 'You are at ${route.destination.shortName}.';
    }
    if (meters >= 1000) {
      final km = (meters / 1000).toStringAsFixed(1);
      return language == AppLanguage.telugu
          ? '${route.destination.shortName} కు ఇంకా సుమారు $km కిలోమీటర్ల దూరం ఉంది.'
          : '${route.destination.shortName} is approximately $km kilometres away.';
    }
    final rounded = ((meters / 5).round() * 5).clamp(5, 995);
    return language == AppLanguage.telugu
        ? '${route.destination.shortName} కు ఇంకా సుమారు $rounded మీటర్ల దూరం ఉంది.'
        : '${route.destination.shortName} is approximately $rounded metres away.';
  }
}
