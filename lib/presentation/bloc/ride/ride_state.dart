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
    this.lastAccuracyMeters,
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
  final double? lastAccuracyMeters;
  final String? errorMessage;
  final LocationReadinessIssue? errorIssue;
  final Ride? lastSavedRide;

  double get avgSpeedMps {
    final secs = elapsedDuration.inMilliseconds / 1000.0;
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
    double? lastAccuracyMeters,
    bool clearAccuracy = false,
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
      lastAccuracyMeters:
          clearAccuracy ? null : (lastAccuracyMeters ?? this.lastAccuracyMeters),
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
        lastAccuracyMeters,
        errorMessage,
        errorIssue,
        lastSavedRide,
      ];
}
