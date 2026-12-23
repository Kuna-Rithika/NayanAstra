/// Optional GPS and walking context matching FastAPI's `LocationContext`.
class LocationData {
  LocationData({
    this.latitude,
    this.longitude,
    this.heading,
    this.speedMps,
    this.accuracyM,
  }) {
    if ((latitude == null) != (longitude == null)) {
      throw ArgumentError(
        'Both latitude and longitude must be provided together.',
      );
    }
    if (latitude != null && (!latitude!.isFinite || latitude! < -90 || latitude! > 90)) {
      throw ArgumentError.value(latitude, 'latitude', 'Must be in [-90, 90].');
    }
    if (longitude != null &&
        (!longitude!.isFinite || longitude! < -180 || longitude! > 180)) {
      throw ArgumentError.value(
        longitude,
        'longitude',
        'Must be in [-180, 180].',
      );
    }
    if (heading != null && (!heading!.isFinite || heading! < 0 || heading! > 360)) {
      throw ArgumentError.value(heading, 'heading', 'Must be in [0, 360].');
    }
    if (speedMps != null && (!speedMps!.isFinite || speedMps! < 0)) {
      throw ArgumentError.value(speedMps, 'speedMps', 'Must be >= 0.');
    }
    if (accuracyM != null && (!accuracyM!.isFinite || accuracyM! < 0)) {
      throw ArgumentError.value(accuracyM, 'accuracyM', 'Must be >= 0.');
    }
  }

  final double? latitude;
  final double? longitude;
  final double? heading;
  final double? speedMps;
  /// Optional client-side horizontal GPS accuracy in metres.
  /// Intentionally omitted from [toJson] to preserve the FastAPI v1 contract.
  final double? accuracyM;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (heading != null) 'heading': heading,
      if (speedMps != null) 'speed_mps': speedMps,
    };
  }
}
