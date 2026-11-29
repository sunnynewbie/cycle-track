import 'package:equatable/equatable.dart';

/// Single GPS sample streamed from the native Android LocationManager.
class TrackPoint extends Equatable {
  const TrackPoint({
    required this.lat,
    required this.lon,
    required this.altitude,
    required this.speedMps,
    required this.accuracy,
    required this.timestampMs,
  });

  final double lat;
  final double lon;
  final double altitude;
  final double speedMps;
  final double accuracy;
  final int timestampMs;

  @override
  List<Object?> get props => [lat, lon, altitude, speedMps, accuracy, timestampMs];
}

/// Persisted summary of a completed bicycle ride.
class Ride extends Equatable {
  const Ride({
    this.id,
    required this.startedAtMs,
    required this.endedAtMs,
    required this.durationMs,
    required this.distanceMeters,
    required this.avgSpeedMps,
    required this.maxSpeedMps,
    required this.elevationGainMeters,
  });

  final int? id;
  final int startedAtMs;
  final int endedAtMs;
  final int durationMs;
  final double distanceMeters;
  final double avgSpeedMps;
  final double maxSpeedMps;
  final double elevationGainMeters;

  @override
  List<Object?> get props => [
        id,
        startedAtMs,
        endedAtMs,
        durationMs,
        distanceMeters,
        avgSpeedMps,
        maxSpeedMps,
        elevationGainMeters,
      ];
}
