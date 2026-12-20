import 'package:equatable/equatable.dart';

import 'activity_type.dart';

/// Single GPS sample streamed from the native Android LocationManager.
class TrackPoint extends Equatable {
  const TrackPoint({
    required this.lat,
    required this.lon,
    required this.altitude,
    required this.speedMps,
    required this.accuracy,
    required this.timestampMs,
    this.verticalAccuracy,
    this.speedAccuracy,
    this.hasSpeed = true,
  });

  final double lat;
  final double lon;
  final double altitude;
  final double speedMps;
  final double accuracy;
  final int timestampMs;

  /// Vertical accuracy in meters (Android API 26+). Null when unavailable,
  /// meaning altitude quality for this fix is unknown rather than good.
  final double? verticalAccuracy;

  /// Speed accuracy in m/s (Android API 26+). Null when unavailable.
  final double? speedAccuracy;

  /// Whether [speedMps] is a real Doppler-derived reading from the location
  /// provider, rather than the `0.0` fallback used when the provider has no
  /// speed for this fix. Distance accumulation must not treat that fallback
  /// as "stationary" — see `RideBloc`.
  final bool hasSpeed;

  @override
  List<Object?> get props => [
        lat,
        lon,
        altitude,
        speedMps,
        accuracy,
        timestampMs,
        verticalAccuracy,
        speedAccuracy,
        hasSpeed,
      ];
}

/// A route reduced to a few dozen positions, enough to show its shape.
typedef RouteOutline = List<({double lat, double lon})>;

/// Persisted summary of a completed ride, run, or walk.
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
    this.elevationLossMeters = 0.0,
    this.caloriesKcal = 0.0,
    this.movingDurationMs = 0,
    this.avgHeartRateBpm,
    this.maxHeartRateBpm,
    this.activityType = ActivityType.cycling,
  });

  final int? id;
  final int startedAtMs;
  final int endedAtMs;
  final int durationMs;
  final double distanceMeters;
  final double avgSpeedMps;
  final double maxSpeedMps;
  final double elevationGainMeters;
  final double elevationLossMeters;
  final double caloriesKcal;
  final int movingDurationMs;

  /// Average/max heart rate in bpm from a paired BLE sensor, if one was
  /// connected during the ride. Null means no sensor was paired, not zero.
  final int? avgHeartRateBpm;
  final int? maxHeartRateBpm;

  final ActivityType activityType;

  /// Distance ÷ moving time only (excludes stationary time) — a more honest
  /// "how fast was I actually riding" figure than [avgSpeedMps].
  double get movingAvgSpeedMps {
    final secs = movingDurationMs / 1000.0;
    if (secs <= 0) return 0.0;
    return distanceMeters / secs;
  }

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
        elevationLossMeters,
        caloriesKcal,
        movingDurationMs,
        avgHeartRateBpm,
        maxHeartRateBpm,
        activityType,
      ];
}
