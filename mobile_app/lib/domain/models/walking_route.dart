import 'dart:math' as math;

import 'package:navastra_app/core/constants/app_language.dart';

/// Geographic coordinate used in pedestrian route polylines and step anchors.
class RoutePoint {
  const RoutePoint({
    required this.latitude,
    required this.longitude,
  });

  final double latitude;
  final double longitude;

  /// Great-circle distance in metres (Haversine formula).
  double distanceTo(double otherLat, double otherLon) =>
      haversineMeters(latitude, longitude, otherLat, otherLon);
}

/// Computes great-circle distance in metres between two WGS-84 coordinates.
double haversineMeters(
  double lat1,
  double lon1,
  double lat2,
  double lon2,
) {
  const earthRadiusM = 6371000.0;
  final dLat = _toRadians(lat2 - lat1);
  final dLon = _toRadians(lon2 - lon1);
  final rLat1 = _toRadians(lat1);
  final rLat2 = _toRadians(lat2);
  final sinDLat = math.sin(dLat / 2);
  final sinDLon = math.sin(dLon / 2);
  final a =
      sinDLat * sinDLat + math.cos(rLat1) * math.cos(rLat2) * sinDLon * sinDLon;
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return earthRadiusM * c;
}

/// Shortest approximate distance (metres) from a point to a route polyline.
double distanceToPolylineMeters(
  double lat,
  double lon,
  List<RoutePoint> polyline,
) {
  if (polyline.isEmpty) {
    return 0.0;
  }
  if (polyline.length == 1) {
    return polyline.first.distanceTo(lat, lon);
  }
  var best = double.infinity;
  for (var i = 0; i < polyline.length - 1; i++) {
    final dist = _distanceToSegmentMeters(lat, lon, polyline[i], polyline[i + 1]);
    if (dist < best) {
      best = dist;
    }
  }
  return best.isFinite ? best : 0.0;
}

double _distanceToSegmentMeters(
  double pLat,
  double pLon,
  RoutePoint a,
  RoutePoint b,
) {
  final refLat = _toRadians((a.latitude + b.latitude) / 2);
  final mPerDegLat = 111320.0;
  final mPerDegLon = 111320.0 * math.cos(refLat);

  final ax = 0.0;
  final ay = 0.0;
  final bx = (b.longitude - a.longitude) * mPerDegLon;
  final by = (b.latitude - a.latitude) * mPerDegLat;
  final px = (pLon - a.longitude) * mPerDegLon;
  final py = (pLat - a.latitude) * mPerDegLat;

  final dx = bx - ax;
  final dy = by - ay;
  final lenSq = dx * dx + dy * dy;
  if (lenSq == 0) {
    return math.sqrt(px * px + py * py);
  }
  final t = ((px * dx + py * dy) / lenSq).clamp(0.0, 1.0);
  final projX = t * dx;
  final projY = t * dy;
  final diffX = px - projX;
  final diffY = py - projY;
  return math.sqrt(diffX * diffX + diffY * diffY);
}

double _toRadians(double deg) => deg * math.pi / 180.0;

/// A searchable destination returned by OpenStreetMap Nominatim.
class DestinationPlace {
  const DestinationPlace({
    required this.displayName,
    required this.shortName,
    required this.latitude,
    required this.longitude,
  });

  final String displayName;
  final String shortName;
  final double latitude;
  final double longitude;

  factory DestinationPlace.fromNominatimJson(Map<String, dynamic> json) {
    final rawDisplay = (json['display_name'] as String?)?.trim() ?? '';
    final rawLat = double.tryParse('${json['lat'] ?? ''}');
    final rawLon = double.tryParse('${json['lon'] ?? ''}');
    if (rawDisplay.isEmpty ||
        rawLat == null ||
        rawLon == null ||
        !rawLat.isFinite ||
        !rawLon.isFinite ||
        rawLat < -90 ||
        rawLat > 90 ||
        rawLon < -180 ||
        rawLon > 180) {
      throw const FormatException('Invalid place returned by OpenStreetMap.');
    }
    final rawName = (json['name'] as String?)?.trim();
    final fallbackShort = rawDisplay.split(',').first.trim();
    return DestinationPlace(
      displayName: rawDisplay,
      shortName: (rawName != null && rawName.isNotEmpty)
          ? rawName
          : (fallbackShort.isNotEmpty ? fallbackShort : rawDisplay),
      latitude: rawLat,
      longitude: rawLon,
    );
  }
}

/// One turn-by-turn pedestrian instruction from OSRM walking routing.
class WalkingStep {
  const WalkingStep({
    required this.instruction,
    required this.distanceM,
    required this.durationS,
    this.maneuverType,
    this.modifier,
    this.streetName,
    this.startLocation,
  });

  final String instruction;
  final double distanceM;
  final double durationS;
  final String? maneuverType;
  final String? modifier;
  final String? streetName;
  final RoutePoint? startLocation;

  /// Returns a clear spoken instruction in English or Telugu.
  String localizedInstruction(AppLanguage language) {
    if (language == AppLanguage.english) {
      return instruction;
    }

    final type = (maneuverType ?? '').toLowerCase();
    final mod = (modifier ?? '').toLowerCase();
    final roundedDist = distanceM >= 1000
        ? '${(distanceM / 1000).toStringAsFixed(1)} కిలోమీటర్లు'
        : '${distanceM.round()} మీటర్లు';

    if (type == 'arrive') {
      return 'మీరు మీ గమ్యాన్ని చేరుకున్నారు.';
    }
    if (mod.contains('left')) {
      return 'ఎడమవైపు తిరిగి $roundedDist నడవండి.';
    }
    if (mod.contains('right')) {
      return 'కుడివైపు తిరిగి $roundedDist నడవండి.';
    }
    if (mod.contains('uturn')) {
      return 'వెనుకకు తిరిగి $roundedDist నడవండి.';
    }
    if (type == 'depart') {
      return 'ముందుకు $roundedDist నడవండి.';
    }
    return 'నేరుగా $roundedDist నడవండి.';
  }
}

/// Complete pedestrian walking route from current GPS position to a destination.
class WalkingRoute {
  const WalkingRoute({
    required this.destination,
    required this.distanceM,
    required this.durationS,
    required this.steps,
    required this.fetchedAt,
    this.waypoints = const [],
  });

  final DestinationPlace destination;
  final double distanceM;
  final double durationS;
  final List<WalkingStep> steps;
  final DateTime fetchedAt;

  /// Optional route polyline coordinates from OSRM GeoJSON geometry.
  final List<RoutePoint> waypoints;

  WalkingStep? get nextStep => steps.isNotEmpty ? steps.first : null;

  /// Remaining straight-line distance (metres) to the destination.
  double remainingDistanceMeters(double lat, double lon) =>
      haversineMeters(lat, lon, destination.latitude, destination.longitude);

  /// Distance off the planned walking route polyline (metres).
  double deviationMeters(double lat, double lon) {
    if (waypoints.length >= 2) {
      return distanceToPolylineMeters(lat, lon, waypoints);
    }
    return remainingDistanceMeters(lat, lon);
  }

  /// True when the user is within [thresholdM] of the destination.
  bool hasArrived(double lat, double lon, {double thresholdM = 18.0}) =>
      remainingDistanceMeters(lat, lon) <= thresholdM;

  /// True when the user moved farther than [thresholdM] off the route polyline.
  bool hasDeviated(double lat, double lon, {double thresholdM = 30.0}) =>
      waypoints.length >= 2 && deviationMeters(lat, lon) > thresholdM;

  /// Finds the nearest upcoming walking step anchor to the user's position.
  WalkingStep? activeStepFor(double lat, double lon) {
    if (steps.isEmpty) {
      return null;
    }
    WalkingStep? closest;
    var bestDist = double.infinity;
    for (final step in steps) {
      final anchor = step.startLocation;
      if (anchor == null) continue;
      final dist = anchor.distanceTo(lat, lon);
      if (dist < bestDist) {
        bestDist = dist;
        closest = step;
      }
    }
    return closest ?? steps.first;
  }

  String get formattedDistance {
    if (distanceM >= 1000) {
      return '${(distanceM / 1000).toStringAsFixed(1)} km';
    }
    return '${distanceM.round()} m';
  }

  String get formattedDuration {
    final minutes = (durationS / 60).round();
    if (minutes <= 1) {
      return '1 min';
    }
    if (minutes >= 60) {
      final hours = minutes ~/ 60;
      final rem = minutes % 60;
      return rem == 0 ? '${hours}h' : '${hours}h ${rem}m';
    }
    return '$minutes min';
  }
}
