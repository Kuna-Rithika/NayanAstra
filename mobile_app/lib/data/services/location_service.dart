import 'dart:async';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:navastra_app/domain/models/location_data.dart';

/// Thin adapter wrapping `geolocator` so unit tests never touch GPS hardware.
abstract interface class LocationAdapter {
  Future<bool> isServiceEnabled();
  Future<LocationData> getCurrentPosition();
  Stream<LocationData> getPositionStream();
}

/// Real Android/platform GPS implementation using `geolocator`.
///
/// Sanitizes unavailable Android heading/speed values (`-1`, `NaN`, `Infinity`)
/// so [LocationData] validation always succeeds cleanly.
class PlatformLocationAdapter implements LocationAdapter {
  const PlatformLocationAdapter();

  static const LocationSettings _settings = LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: 3,
  );

  @override
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  @override
  Future<LocationData> getCurrentPosition() async {
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: _settings,
    );
    return toLocationData(pos);
  }

  @override
  Stream<LocationData> getPositionStream() {
    return Geolocator.getPositionStream(locationSettings: _settings)
        .map(toLocationData);
  }

  /// Converts a raw [Position] into safe, validated [LocationData].
  static LocationData toLocationData(Position pos) {
    final heading = pos.heading.isFinite && pos.heading >= 0 && pos.heading <= 360
        ? pos.heading
        : null;
    final speed = pos.speed.isFinite && pos.speed >= 0 ? pos.speed : null;
    final accuracy =
        pos.accuracy.isFinite && pos.accuracy >= 0 ? pos.accuracy : null;
    return LocationData(
      latitude: pos.latitude,
      longitude: pos.longitude,
      heading: heading,
      speedMps: speed,
      accuracyM: accuracy,
    );
  }
}

/// Manages live GPS tracking for walking guidance and backend location context.
class LocationService {
  LocationService({LocationAdapter? adapter})
      : _adapter = adapter ?? const PlatformLocationAdapter();

  final LocationAdapter _adapter;

  StreamSubscription<LocationData>? _subscription;
  LocationData? _lastLocation;
  bool _isTracking = false;
  int _streamToken = 0;
  String? _lastError;

  LocationData? get lastLocation => _lastLocation;
  bool get isTracking => _isTracking;
  String? get lastError => _lastError;

  /// Fetches a single current GPS fix safely (graceful fallback on emulators).
  Future<LocationData?> getCurrentLocation() async {
    try {
      final enabled = await _adapter.isServiceEnabled();
      if (!enabled) {
        _lastError =
            'Location services (GPS) are turned off. Enable GPS in device settings.';
        return null;
      }
      final fix = await _adapter.getCurrentPosition();
      _lastLocation = fix;
      _lastError = null;
      return fix;
    } on MissingPluginException {
      _lastError = 'GPS is unavailable on this platform.';
      return null;
    } on TimeoutException {
      _lastError = 'GPS fix timed out. Move to an open area and try again.';
      return null;
    } catch (_) {
      _lastError = 'Could not read GPS location on this device.';
      return null;
    }
  }

  /// Starts streaming live GPS updates, invoking [onLocation] for each fix.
  Future<bool> startTracking({
    required void Function(LocationData location) onLocation,
    void Function(String error)? onError,
  }) async {
    if (_isTracking) {
      return true;
    }
    final token = ++_streamToken;
    _lastError = null;

    try {
      final enabled = await _adapter.isServiceEnabled();
      if (token != _streamToken) {
        return false;
      }
      if (!enabled) {
        _lastError =
            'Location services (GPS) are turned off. Enable GPS in device settings.';
        onError?.call(_lastError!);
        return false;
      }

      // Fetch initial fix immediately when available without blocking forever.
      try {
        final initial = await _adapter.getCurrentPosition();
        if (token != _streamToken) {
          return false;
        }
        _lastLocation = initial;
        onLocation(initial);
      } catch (_) {
        // Keep trying with stream updates below.
      }

      if (token != _streamToken) {
        return false;
      }
      _isTracking = true;
      await _subscription?.cancel();
      _subscription = _adapter.getPositionStream().listen(
        (location) {
          if (token != _streamToken) {
            return;
          }
          _lastLocation = location;
          _lastError = null;
          onLocation(location);
        },
        onError: (_) {
          if (token != _streamToken) {
            return;
          }
          _lastError = 'GPS signal lost temporarily.';
          onError?.call(_lastError!);
        },
      );
      return true;
    } on MissingPluginException {
      if (token == _streamToken) {
        _lastError = 'GPS is unavailable on this platform.';
        onError?.call(_lastError!);
      }
      return false;
    } catch (_) {
      if (token == _streamToken) {
        _lastError = 'Could not start GPS tracking.';
        onError?.call(_lastError!);
      }
      return false;
    }
  }

  Future<void> stopTracking() async {
    _streamToken += 1;
    _isTracking = false;
    final existing = _subscription;
    _subscription = null;
    if (existing != null) {
      try {
        await existing.cancel();
      } catch (_) {
        // Safe no-op during teardown.
      }
    }
  }

  Future<void> dispose() async {
    await stopTracking();
  }
}
