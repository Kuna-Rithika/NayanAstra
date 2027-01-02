import 'package:navastra_app/core/constants/navigation_direction.dart';

/// Detected obstacle returned by the AI engine (populated in real mode or STOP dummy).
class DetectedObstacle {
  const DetectedObstacle({
    required this.label,
    required this.confidence,
    this.distanceM,
    this.position,
  });

  final String label;
  final double confidence;
  final double? distanceM;
  final String? position;

  factory DetectedObstacle.fromJson(Map<String, dynamic> json) {
    final rawLabel = json['label'];
    final rawConfidence = json['confidence'];
    if (rawLabel is! String || rawConfidence is! num) {
      throw const FormatException('Invalid obstacle object in server response.');
    }
    return DetectedObstacle(
      label: rawLabel,
      confidence: rawConfidence.toDouble(),
      distanceM: (json['distance_m'] as num?)?.toDouble(),
      position: json['position'] as String?,
    );
  }
}

/// Metadata echoed by FastAPI when a camera frame was uploaded.
class FrameInfo {
  const FrameInfo({
    required this.filename,
    required this.contentType,
    required this.sizeBytes,
  });

  final String filename;
  final String contentType;
  final int sizeBytes;

  factory FrameInfo.fromJson(Map<String, dynamic> json) {
    final filename = json['filename'];
    final contentType = json['content_type'];
    final sizeBytes = json['size_bytes'];
    if (filename is! String || contentType is! String || sizeBytes is! int) {
      throw const FormatException('Invalid frame_info in server response.');
    }
    return FrameInfo(
      filename: filename,
      contentType: contentType,
      sizeBytes: sizeBytes,
    );
  }
}

/// Standard navigation decision response matching FastAPI's `NavigationResponse`.
class NavigationResponse {
  const NavigationResponse({
    required this.direction,
    required this.instruction,
    required this.confidence,
    required this.obstacles,
    required this.engine,
    required this.modelVersion,
    required this.frameReceived,
    this.perceptionVerified = false,
    required this.timestamp,
    this.distanceM,
    this.frameInfo,
  });

  final NavigationDirection direction;
  final String instruction;
  final double confidence;
  final List<DetectedObstacle> obstacles;
  final double? distanceM;
  final String engine;
  final String modelVersion;
  final bool frameReceived;
  final bool perceptionVerified;
  final FrameInfo? frameInfo;
  final DateTime timestamp;

  factory NavigationResponse.fromJson(Map<String, dynamic> json) {
    final rawDirection = json['direction'];
    final rawInstruction = json['instruction'];
    final rawConfidence = json['confidence'];
    final rawEngine = json['engine'];
    final rawModelVersion = json['model_version'];
    final rawPerceptionVerified = json['perception_verified'];
    final rawTimestamp = json['timestamp'];

    if (rawDirection is! String ||
        rawInstruction is! String ||
        rawConfidence is! num ||
        rawEngine is! String ||
        rawModelVersion is! String ||
        rawPerceptionVerified is! bool ||
        rawTimestamp is! String) {
      throw const FormatException(
        'Server response is missing required navigation fields.',
      );
    }

    final rawObstacles = json['obstacles'];
    final obstacles = <DetectedObstacle>[];
    if (rawObstacles is List) {
      for (final item in rawObstacles) {
        if (item is Map<String, dynamic>) {
          obstacles.add(DetectedObstacle.fromJson(item));
        }
      }
    }

    final rawFrameInfo = json['frame_info'];
    final parsedTimestamp = DateTime.tryParse(rawTimestamp);
    if (parsedTimestamp == null) {
      throw FormatException('Invalid timestamp in server response: $rawTimestamp');
    }

    return NavigationResponse(
      direction: NavigationDirection.fromApiValue(rawDirection),
      instruction: rawInstruction,
      confidence: rawConfidence.toDouble(),
      obstacles: obstacles,
      distanceM: (json['distance_m'] as num?)?.toDouble(),
      engine: rawEngine,
      modelVersion: rawModelVersion,
      frameReceived: json['frame_received'] == true,
      perceptionVerified: rawPerceptionVerified,
      frameInfo: rawFrameInfo is Map<String, dynamic>
          ? FrameInfo.fromJson(rawFrameInfo)
          : null,
      timestamp: parsedTimestamp,
    );
  }
}

/// Response model for `GET /health`.
class HealthStatus {
  const HealthStatus({
    required this.status,
    required this.app,
    required this.version,
    required this.engine,
  });

  final String status;
  final String app;
  final String version;
  final String engine;

  bool get isHealthy => status.toLowerCase() == 'ok';

  factory HealthStatus.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final app = json['app'];
    final version = json['version'];
    final engine = json['engine'];
    if (status is! String ||
        app is! String ||
        version is! String ||
        engine is! String) {
      throw const FormatException('Invalid /health response from server.');
    }
    return HealthStatus(
      status: status,
      app: app,
      version: version,
      engine: engine,
    );
  }
}

/// Response model for `GET /api/v1/status`.
class EngineStatus {
  const EngineStatus({
    required this.status,
    required this.engine,
    required this.availableDirections,
    required this.frameEndpoint,
    required this.jsonEndpoint,
    this.dummyStrategy,
  });

  final String status;
  final String engine;
  final String? dummyStrategy;
  final List<NavigationDirection> availableDirections;
  final String frameEndpoint;
  final String jsonEndpoint;

  factory EngineStatus.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final engine = json['engine'];
    final rawDirs = json['available_directions'];
    final frameEndpoint = json['frame_endpoint'];
    final jsonEndpoint = json['json_endpoint'];
    if (status is! String ||
        engine is! String ||
        rawDirs is! List ||
        frameEndpoint is! String ||
        jsonEndpoint is! String) {
      throw const FormatException('Invalid /api/v1/status response from server.');
    }

    return EngineStatus(
      status: status,
      engine: engine,
      dummyStrategy: json['dummy_strategy'] as String?,
      availableDirections: rawDirs
          .whereType<String>()
          .map(NavigationDirection.fromApiValue)
          .toList(growable: false),
      frameEndpoint: frameEndpoint,
      jsonEndpoint: jsonEndpoint,
    );
  }
}
