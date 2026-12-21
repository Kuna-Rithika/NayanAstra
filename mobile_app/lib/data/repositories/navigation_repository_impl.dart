import 'dart:typed_data';

import 'package:navastra_app/core/config/app_config.dart';
import 'package:navastra_app/core/errors/app_exception.dart';
import 'package:navastra_app/data/services/api_client.dart';
import 'package:navastra_app/domain/models/location_data.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';
import 'package:navastra_app/domain/repositories/navigation_repository.dart';

/// Concrete repository calling the NavAstra FastAPI endpoints.
class NavigationRepositoryImpl implements NavigationRepository {
  NavigationRepositoryImpl({
    required this._apiClient,
    required this._baseUrlProvider,
  });

  final ApiClient _apiClient;
  final String Function() _baseUrlProvider;

  Uri _buildUri(String path) {
    final base = AppConfig.normalizeBaseUrl(_baseUrlProvider());
    final validationError = AppConfig.validateBaseUrl(base);
    if (validationError != null) {
      throw AppException(validationError);
    }
    return Uri.parse('$base$path');
  }

  @override
  Future<HealthStatus> checkHealth() async {
    try {
      final json = await _apiClient.getJson(_buildUri(AppConfig.healthPath));
      return HealthStatus.fromJson(json);
    } on FormatException catch (e) {
      throw AppException(e.message);
    }
  }

  @override
  Future<EngineStatus> getEngineStatus() async {
    try {
      final json = await _apiClient.getJson(_buildUri(AppConfig.statusPath));
      return EngineStatus.fromJson(json);
    } on FormatException catch (e) {
      throw AppException(e.message);
    }
  }

  @override
  Future<NavigationResponse> requestDirection({
    LocationData? location,
    String? voiceCommand,
    String? sessionId,
  }) async {
    final body = <String, dynamic>{
      if (location != null) 'location': location.toJson(),
      if (voiceCommand != null && voiceCommand.trim().isNotEmpty)
        'voice_command': voiceCommand.trim(),
      if (sessionId != null && sessionId.trim().isNotEmpty)
        'session_id': sessionId.trim(),
    };

    try {
      final json = await _apiClient.postJson(
        _buildUri(AppConfig.navigatePath),
        body,
      );
      return NavigationResponse.fromJson(json);
    } on FormatException catch (e) {
      throw AppException(e.message);
    }
  }

  @override
  Future<NavigationResponse> requestDirectionFromFrame({
    required Uint8List imageBytes,
    required String filename,
    LocationData? location,
    String? voiceCommand,
    String? sessionId,
  }) async {
    final fields = <String, String>{
      if (location?.latitude != null) 'latitude': '${location!.latitude}',
      if (location?.longitude != null) 'longitude': '${location!.longitude}',
      if (location?.heading != null) 'heading': '${location!.heading}',
      if (location?.speedMps != null) 'speed_mps': '${location!.speedMps}',
      if (voiceCommand != null && voiceCommand.trim().isNotEmpty)
        'voice_command': voiceCommand.trim(),
      if (sessionId != null && sessionId.trim().isNotEmpty)
        'session_id': sessionId.trim(),
    };

    try {
      final json = await _apiClient.postMultipartFrame(
        _buildUri(AppConfig.navigateFramePath),
        imageBytes: imageBytes,
        filename: filename,
        fields: fields,
      );
      return NavigationResponse.fromJson(json);
    } on FormatException catch (e) {
      throw AppException(e.message);
    }
  }
}
