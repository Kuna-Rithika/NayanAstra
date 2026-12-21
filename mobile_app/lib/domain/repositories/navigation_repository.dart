import 'dart:typed_data';

import 'package:navastra_app/domain/models/location_data.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';

/// Contract between UI controllers and the backend communication layer.
abstract interface class NavigationRepository {
  Future<HealthStatus> checkHealth();

  Future<EngineStatus> getEngineStatus();

  Future<NavigationResponse> requestDirection({
    LocationData? location,
    String? voiceCommand,
    String? sessionId,
  });

  /// Ready for Day 5 Camera integration.
  Future<NavigationResponse> requestDirectionFromFrame({
    required Uint8List imageBytes,
    required String filename,
    LocationData? location,
    String? voiceCommand,
    String? sessionId,
  });
}
