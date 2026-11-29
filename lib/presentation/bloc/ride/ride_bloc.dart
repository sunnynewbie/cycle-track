import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/utils/ride_math.dart';
import '../../../domain/entities/ride.dart';
import '../../../domain/repositories/ride_repository.dart';
import 'ride_event.dart';
import 'ride_state.dart';

class RideBloc extends Bloc<RideEvent, RideState> {
  RideBloc({required this._repository}) : super(const RideState()) {
    on<RideInitialized>(_onInitialized);
    on<RideStarted>(_onStarted);
    on<RidePaused>(_onPaused);
    on<RideResumed>(_onResumed);
    on<RideStopped>(_onStopped);
    on<RideDiscarded>(_onDiscarded);
    on<RideUnitsToggled>(_onUnitsToggled);
    on<RideFullScreenToggled>(_onFullScreenToggled);
    on<RideErrorCleared>(_onErrorCleared);
    on<RideOpenSettingsRequested>(_onOpenSettingsRequested);
    on<RideLocationReceived>(_onLocationReceived);
    on<RideLocationStreamFailed>(_onLocationStreamFailed);
    on<RideTicked>(_onTicked);
  }

  final RideRepository _repository;

  int? _startedAtMs;
  Duration _accumulatedDuration = Duration.zero;
  DateTime? _segmentStartTime;
  double? _lastElevationAnchor;
  DateTime? _lastNotificationUpdate;
  Timer? _ticker;
  StreamSubscription<TrackPoint>? _locationSub;

  Duration _currentElapsed() {
    if (state.status == RideStatus.recording && _segmentStartTime != null) {
      return _accumulatedDuration + DateTime.now().difference(_segmentStartTime!);
    }
    return _accumulatedDuration;
  }

  Future<void> _onInitialized(
    RideInitialized event,
    Emitter<RideState> emit,
  ) async {
    try {
      final isMetric = await _repository.getIsMetric();
      emit(state.copyWith(isMetric: isMetric));
    } catch (_) {
      // Fallback to default metric units if settings read fails.
    }
  }

  Future<void> _onStarted(RideStarted event, Emitter<RideState> emit) async {
    try {
      await _repository.ensureLocationReady();
    } on LocationReadinessException catch (e) {
      emit(state.copyWith(errorMessage: e.message, errorIssue: e.issue));
      return;
    } catch (e) {
      emit(state.copyWith(errorMessage: e.toString()));
      return;
    }

    _resetInternalTracking();
    _startedAtMs = DateTime.now().millisecondsSinceEpoch;
    _segmentStartTime = DateTime.now();

    await _locationSub?.cancel();
    _locationSub = _repository.locationStream.listen(
      (point) => add(RideLocationReceived(point)),
      onError: (Object err) => add(RideLocationStreamFailed(err.toString())),
    );

    try {
      await _repository.startTracking();
    } catch (e) {
      await _locationSub?.cancel();
      _locationSub = null;
      emit(state.copyWith(status: RideStatus.idle, errorMessage: e.toString()));
      return;
    }

    _startTicker();
    emit(
      RideState(
        status: RideStatus.recording,
        isMetric: state.isMetric,
        isFullScreen: state.isFullScreen,
      ),
    );
  }

  Future<void> _onPaused(RidePaused event, Emitter<RideState> emit) async {
    if (state.status != RideStatus.recording) return;
    if (_segmentStartTime != null) {
      _accumulatedDuration += DateTime.now().difference(_segmentStartTime!);
      _segmentStartTime = null;
    }
    _stopTicker();
    try {
      await _repository.pauseTracking();
    } catch (e) {
      emit(state.copyWith(errorMessage: e.toString()));
    }
    emit(
      state.copyWith(
        status: RideStatus.paused,
        currentSpeedMps: 0.0,
        elapsedDuration: _accumulatedDuration,
      ),
    );
  }

  Future<void> _onResumed(RideResumed event, Emitter<RideState> emit) async {
    if (state.status != RideStatus.paused) return;
    _segmentStartTime = DateTime.now();
    try {
      await _repository.resumeTracking();
    } catch (e) {
      emit(state.copyWith(errorMessage: e.toString()));
    }
    _startTicker();
    emit(state.copyWith(status: RideStatus.recording));
  }

  Future<void> _onStopped(RideStopped event, Emitter<RideState> emit) async {
    if (state.status == RideStatus.idle) return;
    final totalDuration = _currentElapsed();

    _stopTicker();
    await _locationSub?.cancel();
    _locationSub = null;
    try {
      await _repository.stopTracking();
    } catch (_) {
      // Continue saving even if native service was already stopped.
    }

    final endedAtMs = DateTime.now().millisecondsSinceEpoch;
    final durationMs = totalDuration.inMilliseconds;
    Ride? savedRide;
    String? saveError;

    if (durationMs >= 1000 || state.points.isNotEmpty) {
      final secs = durationMs / 1000.0;
      final avgSpeed = secs > 0 ? state.distanceMeters / secs : 0.0;
      final ride = Ride(
        startedAtMs: _startedAtMs ?? endedAtMs,
        endedAtMs: endedAtMs,
        durationMs: durationMs,
        distanceMeters: state.distanceMeters,
        avgSpeedMps: avgSpeed,
        maxSpeedMps: state.maxSpeedMps,
        elevationGainMeters: state.elevationGainMeters,
      );
      try {
        final id = await _repository.saveRide(ride, state.points);
        savedRide = Ride(
          id: id,
          startedAtMs: ride.startedAtMs,
          endedAtMs: ride.endedAtMs,
          durationMs: ride.durationMs,
          distanceMeters: ride.distanceMeters,
          avgSpeedMps: ride.avgSpeedMps,
          maxSpeedMps: ride.maxSpeedMps,
          elevationGainMeters: ride.elevationGainMeters,
        );
      } catch (e) {
        saveError = 'Could not save ride: $e';
      }
    }

    _resetInternalTracking();
    emit(
      RideState(
        status: RideStatus.idle,
        isMetric: state.isMetric,
        isFullScreen: state.isFullScreen,
        lastSavedRide: savedRide,
        errorMessage: saveError,
      ),
    );
  }

  Future<void> _onDiscarded(RideDiscarded event, Emitter<RideState> emit) async {
    if (state.status == RideStatus.idle) return;
    _stopTicker();
    await _locationSub?.cancel();
    _locationSub = null;
    try {
      await _repository.stopTracking();
    } catch (_) {
      // Ignore stop errors when discarding.
    }
    _resetInternalTracking();
    emit(
      RideState(
        status: RideStatus.idle,
        isMetric: state.isMetric,
        isFullScreen: state.isFullScreen,
      ),
    );
  }

  Future<void> _onUnitsToggled(
    RideUnitsToggled event,
    Emitter<RideState> emit,
  ) async {
    final nextMetric = !state.isMetric;
    emit(state.copyWith(isMetric: nextMetric));
    try {
      await _repository.setIsMetric(nextMetric);
    } catch (_) {
      // Keep in-memory unit toggle even if persistence fails.
    }
  }

  void _onFullScreenToggled(
    RideFullScreenToggled event,
    Emitter<RideState> emit,
  ) {
    emit(state.copyWith(isFullScreen: !state.isFullScreen));
  }

  void _onErrorCleared(RideErrorCleared event, Emitter<RideState> emit) {
    if (state.errorMessage != null) {
      emit(state.copyWith(clearError: true));
    }
  }

  Future<void> _onOpenSettingsRequested(
    RideOpenSettingsRequested event,
    Emitter<RideState> emit,
  ) async {
    try {
      if (state.errorIssue == LocationReadinessIssue.gpsDisabled) {
        await _repository.openLocationSettings();
      } else {
        await _repository.openAppSettings();
      }
      emit(state.copyWith(clearError: true));
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Unable to open settings: $e'));
    }
  }

  void _onLocationStreamFailed(
    RideLocationStreamFailed event,
    Emitter<RideState> emit,
  ) {
    emit(state.copyWith(errorMessage: event.message));
  }

  void _onTicked(RideTicked event, Emitter<RideState> emit) {
    if (state.status != RideStatus.recording) return;
    emit(state.copyWith(elapsedDuration: _currentElapsed()));
  }

  void _onLocationReceived(RideLocationReceived event, Emitter<RideState> emit) {
    if (state.status != RideStatus.recording) return;
    final point = event.point;

    // Reject malformed, out-of-range, or negative-accuracy coordinates.
    if (point.lat.isNaN ||
        point.lon.isNaN ||
        point.lat < -90.0 ||
        point.lat > 90.0 ||
        point.lon < -180.0 ||
        point.lon > 180.0 ||
        point.accuracy < 0.0) {
      return;
    }

    // Discard low-accuracy GPS fixes to prevent wild distance jumps.
    if (point.accuracy > 25.0) {
      emit(state.copyWith(lastAccuracyMeters: point.accuracy));
      return;
    }

    const minCyclingSpeedMps = 1.2; // ~4.3 km/h; filters standing/walking drift.
    const maxCyclingSpeedMps = 35.0; // ~126 km/h; filters GPS teleport spikes.

    var distance = state.distanceMeters;
    if (state.points.isNotEmpty) {
      final prev = state.points.last;
      final segmentM = haversineMeters(prev.lat, prev.lon, point.lat, point.lon);
      final dtSec = (point.timestampMs - prev.timestampMs) / 1000.0;
      final impliedSpeed = dtSec > 0 ? segmentM / dtSec : 0.0;
      final minMoveM = math.max(3.0, math.min(8.0, point.accuracy * 0.4));

      if (dtSec > 0 && impliedSpeed > maxCyclingSpeedMps) {
        emit(state.copyWith(lastAccuracyMeters: point.accuracy));
        return;
      }

      final isMoving = segmentM >= minMoveM &&
          (point.speedMps >= minCyclingSpeedMps || impliedSpeed >= minCyclingSpeedMps);
      if (!isMoving) {
        // Stationary GPS drift: clamp speed to 0 and do not append drifted point.
        emit(
          state.copyWith(
            currentSpeedMps: 0.0,
            lastAccuracyMeters: point.accuracy,
          ),
        );
        return;
      }
      distance += segmentM;
    }

    final validSpeed = point.speedMps >= minCyclingSpeedMps &&
            point.speedMps <= maxCyclingSpeedMps
        ? point.speedMps
        : 0.0;

    var maxSpeed = state.maxSpeedMps;
    if (state.points.isNotEmpty && validSpeed > maxSpeed) {
      maxSpeed = validSpeed;
    }

    var elevationGain = state.elevationGainMeters;
    if (_lastElevationAnchor == null) {
      _lastElevationAnchor = point.altitude;
    } else {
      final diff = point.altitude - _lastElevationAnchor!;
      // 2m deadband prevents GPS altitude noise from inflating elevation gain.
      if (diff >= 2.0) {
        elevationGain += diff;
        _lastElevationAnchor = point.altitude;
      } else if (diff <= -2.0) {
        _lastElevationAnchor = point.altitude;
      }
    }

    emit(
      state.copyWith(
        points: List.unmodifiable([...state.points, point]),
        distanceMeters: distance,
        currentSpeedMps: validSpeed,
        maxSpeedMps: maxSpeed,
        elevationGainMeters: elevationGain,
        lastAccuracyMeters: point.accuracy,
      ),
    );

    final now = DateTime.now();
    if (_lastNotificationUpdate == null ||
        now.difference(_lastNotificationUpdate!).inSeconds >= 3) {
      _lastNotificationUpdate = now;
      final speed = RideUnits.speedValue(validSpeed, isMetric: state.isMetric);
      final spdUnit = RideUnits.speedUnit(isMetric: state.isMetric);
      final dist = RideUnits.distanceValue(distance, isMetric: state.isMetric);
      final distUnit = RideUnits.distanceUnit(isMetric: state.isMetric);
      unawaited(_repository.updateLiveNotification('$speed $spdUnit • $dist $distUnit'));
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      add(const RideTicked());
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  void _resetInternalTracking() {
    _startedAtMs = null;
    _accumulatedDuration = Duration.zero;
    _segmentStartTime = null;
    _lastElevationAnchor = null;
    _lastNotificationUpdate = null;
  }

  @override
  Future<void> close() async {
    _stopTicker();
    await _locationSub?.cancel();
    return super.close();
  }
}
