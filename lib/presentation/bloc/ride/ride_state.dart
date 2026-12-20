import 'package:equatable/equatable.dart';

import '../../../domain/entities/activity_type.dart';
import '../../../domain/entities/ride.dart';
import '../../../domain/repositories/ride_repository.dart';

enum RideStatus { idle, recording, paused }

/// Single immutable state holding all live-ride variables for granular BlocSelector updates.
class RideState extends Equatable {
  const RideState({
    this.status = RideStatus.idle,
    this.isMetric = true,
    this.isFullScreen = false,
    this.points = const [],
    this.distanceMeters = 0.0,
    this.elapsedDuration = Duration.zero,
    this.currentSpeedMps = 0.0,
    this.maxSpeedMps = 0.0,
    this.elevationGainMeters = 0.0,
    this.elevationLossMeters = 0.0,
    this.caloriesKcal = 0.0,
    this.movingDurationMs = 0,
    this.riderWeightKg = 75.0,
    this.lastAccuracyMeters,
    this.isWeakSignal = false,
    this.errorMessage,
    this.errorIssue,
    this.lastSavedRide,
    this.currentHeartRateBpm,
    this.avgHeartRateBpm,
    this.maxHeartRateBpm,
    this.isSensorConnected = false,
    this.activityType = ActivityType.cycling,
    this.autoPauseEnabled = true,
    this.isAutoPaused = false,
    this.announceDistance = true,
    this.announceEvents = true,
  });

  final RideStatus status;
  final bool isMetric;
  final bool isFullScreen;
  final List<TrackPoint> points;
  final double distanceMeters;
  final Duration elapsedDuration;
  final double currentSpeedMps;
  final double maxSpeedMps;
  final double elevationGainMeters;
  final double elevationLossMeters;
  final double caloriesKcal;
  final int movingDurationMs;

  /// Rider weight used for the calorie/effort estimate; set once from
  /// settings on `RideInitialized`.
  final double riderWeightKg;
  final double? lastAccuracyMeters;

  /// True once several consecutive GPS fixes in a row have been rejected for
  /// poor accuracy, so the UI can tell the rider the signal is degraded
  /// instead of silently freezing the last good reading.
  final bool isWeakSignal;
  final String? errorMessage;
  final LocationReadinessIssue? errorIssue;
  final Ride? lastSavedRide;

  /// Live reading, running average, and running max from a paired BLE
  /// heart-rate sensor. Null/false when no sensor is connected — the UI
  /// falls back to the physics-based effort estimate in that case.
  final int? currentHeartRateBpm;
  final double? avgHeartRateBpm;
  final int? maxHeartRateBpm;
  final bool isSensorConnected;

  /// Which activity is being/was recorded. Only changeable while idle — once
  /// a ride starts, the speed thresholds and calorie model it selects are
  /// locked in for that session.
  final ActivityType activityType;

  /// Rider's setting: pause by itself when stopped, resume when moving.
  final bool autoPauseEnabled;

  /// True while [status] is paused because the rider stopped (not because
  /// they tapped Pause). GPS keeps running so movement can resume the ride.
  final bool isAutoPaused;

  /// Rider's settings: read each completed km/mile aloud, and read start,
  /// pause, resume and finish aloud.
  final bool announceDistance;
  final bool announceEvents;

  double get avgSpeedMps {
    final secs = elapsedDuration.inMilliseconds / 1000.0;
    if (secs <= 0) return 0.0;
    return distanceMeters / secs;
  }

  /// Distance ÷ moving time only (excludes stationary time) — a more honest
  /// "how fast was I actually riding" figure than [avgSpeedMps].
  double get movingAvgSpeedMps {
    final secs = movingDurationMs / 1000.0;
    if (secs <= 0) return 0.0;
    return distanceMeters / secs;
  }

  RideState copyWith({
    RideStatus? status,
    bool? isMetric,
    bool? isFullScreen,
    List<TrackPoint>? points,
    double? distanceMeters,
    Duration? elapsedDuration,
    double? currentSpeedMps,
    double? maxSpeedMps,
    double? elevationGainMeters,
    double? elevationLossMeters,
    double? caloriesKcal,
    int? movingDurationMs,
    double? riderWeightKg,
    double? lastAccuracyMeters,
    bool clearAccuracy = false,
    bool? isWeakSignal,
    String? errorMessage,
    LocationReadinessIssue? errorIssue,
    bool clearError = false,
    Ride? lastSavedRide,
    bool clearLastSavedRide = false,
    int? currentHeartRateBpm,
    bool clearCurrentHeartRate = false,
    double? avgHeartRateBpm,
    int? maxHeartRateBpm,
    bool? isSensorConnected,
    ActivityType? activityType,
    bool? autoPauseEnabled,
    bool? isAutoPaused,
    bool? announceDistance,
    bool? announceEvents,
  }) {
    return RideState(
      status: status ?? this.status,
      isMetric: isMetric ?? this.isMetric,
      isFullScreen: isFullScreen ?? this.isFullScreen,
      points: points ?? this.points,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      elapsedDuration: elapsedDuration ?? this.elapsedDuration,
      currentSpeedMps: currentSpeedMps ?? this.currentSpeedMps,
      maxSpeedMps: maxSpeedMps ?? this.maxSpeedMps,
      elevationGainMeters: elevationGainMeters ?? this.elevationGainMeters,
      elevationLossMeters: elevationLossMeters ?? this.elevationLossMeters,
      caloriesKcal: caloriesKcal ?? this.caloriesKcal,
      movingDurationMs: movingDurationMs ?? this.movingDurationMs,
      riderWeightKg: riderWeightKg ?? this.riderWeightKg,
      lastAccuracyMeters:
          clearAccuracy ? null : (lastAccuracyMeters ?? this.lastAccuracyMeters),
      isWeakSignal: isWeakSignal ?? this.isWeakSignal,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      errorIssue: clearError ? null : (errorIssue ?? this.errorIssue),
      lastSavedRide:
          clearLastSavedRide ? null : (lastSavedRide ?? this.lastSavedRide),
      currentHeartRateBpm: clearCurrentHeartRate
          ? null
          : (currentHeartRateBpm ?? this.currentHeartRateBpm),
      avgHeartRateBpm: avgHeartRateBpm ?? this.avgHeartRateBpm,
      maxHeartRateBpm: maxHeartRateBpm ?? this.maxHeartRateBpm,
      isSensorConnected: isSensorConnected ?? this.isSensorConnected,
      activityType: activityType ?? this.activityType,
      autoPauseEnabled: autoPauseEnabled ?? this.autoPauseEnabled,
      isAutoPaused: isAutoPaused ?? this.isAutoPaused,
      announceDistance: announceDistance ?? this.announceDistance,
      announceEvents: announceEvents ?? this.announceEvents,
    );
  }

  @override
  List<Object?> get props => [
        status,
        isMetric,
        isFullScreen,
        points,
        distanceMeters,
        elapsedDuration,
        currentSpeedMps,
        maxSpeedMps,
        elevationGainMeters,
        elevationLossMeters,
        caloriesKcal,
        movingDurationMs,
        riderWeightKg,
        lastAccuracyMeters,
        isWeakSignal,
        errorMessage,
        errorIssue,
        lastSavedRide,
        currentHeartRateBpm,
        avgHeartRateBpm,
        maxHeartRateBpm,
        isSensorConnected,
        activityType,
        autoPauseEnabled,
        isAutoPaused,
        announceDistance,
        announceEvents,
      ];
}
