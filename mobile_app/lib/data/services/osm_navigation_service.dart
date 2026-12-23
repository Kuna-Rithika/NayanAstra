import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:navastra_app/core/config/app_config.dart';
import 'package:navastra_app/core/errors/app_exception.dart';
import 'package:navastra_app/domain/models/walking_route.dart';

/// Free OpenStreetMap client (no paid API keys required):
/// - **Nominatim** for destination search & reverse geocoding ("where am I")
/// - **OSRM pedestrian server** (`routing.openstreetmap.de/routed-foot`) for
///   turn-by-turn walking routes.
///
/// Follows Nominatim usage policy with a descriptive `User-Agent`, polite
/// rate limiting (>= 1 s between requests), and in-memory caching.
class OsmNavigationService {
  OsmNavigationService({
    http.Client? httpClient,
    DateTime Function()? clock,
    Future<void> Function(Duration)? delay,
    this.timeout = AppConfig.requestTimeout,
    this.minNominatimInterval = const Duration(seconds: 1),
  })  : _client = httpClient ?? http.Client(),
        _ownsClient = httpClient == null,
        _clock = clock ?? DateTime.now,
        _delay = delay ?? Future<void>.delayed;

  static const String _userAgent =
      'NavAstra-StudentProject/1.0 (https://github.com/Kuna-Rithika/NayanAstra)';
  static const String _nominatimBase = 'https://nominatim.openstreetmap.org';
  static const String _osrmFootBase =
      'https://routing.openstreetmap.de/routed-foot/route/v1/foot';

  final http.Client _client;
  final bool _ownsClient;
  final DateTime Function() _clock;
  final Future<void> Function(Duration) _delay;
  final Duration timeout;
  final Duration minNominatimInterval;

  DateTime? _lastNominatimCall;
  final Map<String, List<DestinationPlace>> _searchCache = {};
  final Map<String, String> _addressCache = {};
  final Map<String, WalkingRoute> _routeCache = {};

  Map<String, String> get _headers => const {
        'User-Agent': _userAgent,
        'Accept': 'application/json',
        'Accept-Language': 'en',
      };

  Future<void> _respectNominatimRateLimit() async {
    final now = _clock();
    final last = _lastNominatimCall;
    if (last != null) {
      final earliestNext = last.add(minNominatimInterval);
      if (now.isBefore(earliestNext)) {
        // Reserve this time slot before awaiting so concurrent callers queue cleanly.
        _lastNominatimCall = earliestNext;
        await _delay(earliestNext.difference(now));
        return;
      }
    }
    _lastNominatimCall = now;
  }

  static double _safeNonNegative(Object? raw) {
    final value = (raw as num?)?.toDouble();
    if (value == null || !value.isFinite || value < 0) {
      return 0.0;
    }
    return value;
  }

  /// Searches OpenStreetMap places matching [query] (max 5 results).
  Future<List<DestinationPlace>> searchDestinations(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      return const [];
    }
    final cacheKey = trimmed.toLowerCase();
    final cached = _searchCache[cacheKey];
    if (cached != null) {
      return cached;
    }

    await _respectNominatimRateLimit();
    final uri = Uri.parse('$_nominatimBase/search').replace(
      queryParameters: {
        'q': trimmed,
        'format': 'jsonv2',
        'limit': '5',
        'addressdetails': '0',
      },
    );

    try {
      final response = await _client.get(uri, headers: _headers).timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AppException(
          'OpenStreetMap search failed (HTTP ${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }
      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      final decoded = jsonDecode(body);
      if (decoded is! List) {
        throw const AppException('Unexpected OpenStreetMap search response.');
      }

      final places = <DestinationPlace>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          try {
            places.add(DestinationPlace.fromNominatimJson(item));
          } on FormatException {
            // Skip malformed individual place entries.
          }
        }
      }
      if (places.isNotEmpty) {
        _searchCache[cacheKey] = places;
      }
      return places;
    } on AppException {
      rethrow;
    } on TimeoutException {
      throw const AppException(
        'OpenStreetMap search timed out. Check your internet connection.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const AppException(
        'Cannot reach OpenStreetMap right now. Check your internet connection.',
        isNetworkError: true,
      );
    } on FormatException {
      throw const AppException('Could not parse OpenStreetMap search results.');
    }
  }

  /// Converts GPS coordinates into a short human-readable street/area address.
  Future<String> reverseGeocode(double latitude, double longitude) async {
    final key = '${latitude.toStringAsFixed(4)},${longitude.toStringAsFixed(4)}';
    final cached = _addressCache[key];
    if (cached != null) {
      return cached;
    }

    await _respectNominatimRateLimit();
    final uri = Uri.parse('$_nominatimBase/reverse').replace(
      queryParameters: {
        'lat': latitude.toStringAsFixed(6),
        'lon': longitude.toStringAsFixed(6),
        'format': 'jsonv2',
        'zoom': '18',
      },
    );

    try {
      final response = await _client.get(uri, headers: _headers).timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AppException(
          'Address lookup failed (HTTP ${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }
      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const AppException('Unexpected address lookup response.');
      }

      final display = _shortenAddress(decoded);
      _addressCache[key] = display;
      return display;
    } on AppException {
      rethrow;
    } on TimeoutException {
      throw const AppException(
        'Address lookup timed out.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const AppException(
        'Cannot reach OpenStreetMap for address lookup.',
        isNetworkError: true,
      );
    } on FormatException {
      throw const AppException('Could not parse address response.');
    }
  }

  /// Fetches a pedestrian walking route from current GPS coords to [destination].
  Future<WalkingRoute> fetchWalkingRoute({
    required double fromLatitude,
    required double fromLongitude,
    required DestinationPlace destination,
  }) async {
    final key =
        '${fromLatitude.toStringAsFixed(4)},${fromLongitude.toStringAsFixed(4)}'
        '->${destination.latitude.toStringAsFixed(4)},${destination.longitude.toStringAsFixed(4)}';
    final cached = _routeCache[key];
    if (cached != null) {
      return cached;
    }

    final uri = Uri.parse(
      '$_osrmFootBase/'
      '${fromLongitude.toStringAsFixed(6)},${fromLatitude.toStringAsFixed(6)};'
      '${destination.longitude.toStringAsFixed(6)},${destination.latitude.toStringAsFixed(6)}',
    ).replace(
      queryParameters: {
        'overview': 'simplified',
        'geometries': 'geojson',
        'steps': 'true',
      },
    );

    try {
      final response = await _client.get(uri, headers: _headers).timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AppException(
          'Walking route lookup failed (HTTP ${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }

      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const AppException('Unexpected walking route response.');
      }

      final code = decoded['code'] as String?;
      final routes = decoded['routes'];
      if (code != 'Ok' || routes is! List || routes.isEmpty) {
        throw const AppException(
          'No walking route found between your location and that destination.',
        );
      }

      final firstRoute = routes.first;
      if (firstRoute is! Map<String, dynamic>) {
        throw const AppException('Invalid route data received.');
      }

      final distanceM = _safeNonNegative(firstRoute['distance']);
      final durationS = _safeNonNegative(firstRoute['duration']);
      final steps = _parseSteps(firstRoute);
      final waypoints = _parseWaypoints(firstRoute);

      final route = WalkingRoute(
        destination: destination,
        distanceM: distanceM,
        durationS: durationS,
        steps: steps,
        fetchedAt: _clock(),
        waypoints: waypoints,
      );
      _routeCache[key] = route;
      return route;
    } on AppException {
      rethrow;
    } on TimeoutException {
      throw const AppException(
        'Walking route request timed out.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const AppException(
        'Cannot reach OpenStreetMap walking router.',
        isNetworkError: true,
      );
    } on FormatException {
      throw const AppException('Could not parse walking route data.');
    }
  }

  List<WalkingStep> _parseSteps(Map<String, dynamic> routeJson) {
    final legs = routeJson['legs'];
    if (legs is! List) {
      return const [];
    }

    final parsed = <WalkingStep>[];
    for (final leg in legs) {
      if (leg is! Map<String, dynamic>) continue;
      final rawSteps = leg['steps'];
      if (rawSteps is! List) continue;
      for (final rawStep in rawSteps) {
        if (rawStep is! Map<String, dynamic>) continue;
        final maneuver = rawStep['maneuver'];
        final maneuverMap =
            maneuver is Map<String, dynamic> ? maneuver : const <String, dynamic>{};
        final type = maneuverMap['type'] as String?;
        final modifier = maneuverMap['modifier'] as String?;
        final name = (rawStep['name'] as String?)?.trim();
        final distanceM = _safeNonNegative(rawStep['distance']);
        final durationS = _safeNonNegative(rawStep['duration']);
        final startLocation = _parseCoordinatePair(maneuverMap['location']);

        parsed.add(
          WalkingStep(
            instruction: _buildEnglishInstruction(
              type: type,
              modifier: modifier,
              streetName: name,
              distanceM: distanceM,
            ),
            distanceM: distanceM,
            durationS: durationS,
            maneuverType: type,
            modifier: modifier,
            streetName: (name != null && name.isNotEmpty) ? name : null,
            startLocation: startLocation,
          ),
        );
      }
    }
    return parsed;
  }

  List<RoutePoint> _parseWaypoints(Map<String, dynamic> routeJson) {
    final geometry = routeJson['geometry'];
    if (geometry is! Map<String, dynamic>) {
      return const [];
    }
    final coords = geometry['coordinates'];
    if (coords is! List) {
      return const [];
    }
    final points = <RoutePoint>[];
    for (final item in coords) {
      final pt = _parseCoordinatePair(item);
      if (pt != null) {
        points.add(pt);
      }
    }
    return points;
  }

  /// Parses GeoJSON `[longitude, latitude]` into a validated [RoutePoint].
  RoutePoint? _parseCoordinatePair(Object? raw) {
    if (raw is! List || raw.length < 2) {
      return null;
    }
    final lon = (raw[0] as num?)?.toDouble();
    final lat = (raw[1] as num?)?.toDouble();
    if (lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat < -90 ||
        lat > 90 ||
        lon < -180 ||
        lon > 180) {
      return null;
    }
    return RoutePoint(latitude: lat, longitude: lon);
  }

  String _buildEnglishInstruction({
    required String? type,
    required String? modifier,
    required String? streetName,
    required double distanceM,
  }) {
    final normType = (type ?? '').toLowerCase();
    final normMod = (modifier ?? '').toLowerCase();
    final onStreet =
        (streetName != null && streetName.isNotEmpty) ? ' onto $streetName' : '';
    final distText = distanceM >= 1000
        ? '${(distanceM / 1000).toStringAsFixed(1)} km'
        : '${distanceM.round()} m';

    if (normType == 'arrive') {
      return 'You have arrived at your destination.';
    }
    if (normType == 'depart') {
      final heading = normMod.isNotEmpty ? ' $normMod' : '';
      return 'Head$heading$onStreet for $distText.';
    }
    if (normType == 'turn' || normType == 'end of road' || normType == 'fork') {
      final dir = normMod.isNotEmpty ? normMod : 'ahead';
      return 'Turn $dir$onStreet for $distText.';
    }
    if (normType == 'roundabout' || normType == 'rotary') {
      return 'At the roundabout, continue$onStreet for $distText.';
    }
    if (normType == 'continue' || normType == 'new name') {
      return 'Continue straight$onStreet for $distText.';
    }
    if (normMod.contains('left') || normMod.contains('right')) {
      return 'Keep $normMod$onStreet for $distText.';
    }
    return 'Walk straight$onStreet for $distText.';
  }

  String _shortenAddress(Map<String, dynamic> decoded) {
    final address = decoded['address'];
    if (address is Map<String, dynamic>) {
      final parts = <String>[];
      for (final key in const [
        'road',
        'neighbourhood',
        'suburb',
        'city',
        'town',
        'village',
      ]) {
        final val = (address[key] as String?)?.trim();
        if (val != null && val.isNotEmpty && !parts.contains(val)) {
          parts.add(val);
        }
        if (parts.length == 3) break;
      }
      if (parts.isNotEmpty) {
        return parts.join(', ');
      }
    }
    final display = (decoded['display_name'] as String?)?.trim() ?? '';
    if (display.isEmpty) {
      throw const AppException('No street address found for this location.');
    }
    return display.split(',').take(3).map((e) => e.trim()).join(', ');
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
