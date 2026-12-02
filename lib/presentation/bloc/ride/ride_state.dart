import 'package:equatable/equatable.dart';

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
      ];
}
