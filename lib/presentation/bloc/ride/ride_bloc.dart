import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/utils/effort_math.dart';
import '../../../core/utils/ride_math.dart';
import '../../../core/utils/run_math.dart';
import '../../../core/utils/voice_messages.dart';
import '../../../domain/entities/activity_type.dart';
import '../../../domain/entities/heart_rate_reading.dart';
import '../../../domain/entities/ride.dart';
import '../../../domain/repositories/ride_repository.dart';
import 'ride_event.dart';
import 'ride_state.dart';

class RideBloc extends Bloc<RideEvent, RideState> {
  /// [now] is injectable so tests can move time forward without waiting.
  RideBloc({required this._repository, DateTime Function()? now})
      : _now = now ?? DateTime.now,
        super(const RideState()) {
    on<RideInitialized>(_onInitialized);
    on<RideStarted>(_onStarted);
    on<RideActivityTypeChanged>(_onActivityTypeChanged);
    on<RidePaused>(_onPaused);
    on<RideResumed>(_onResumed);
    on<RideStopped>(_onStopped);
    on<RideDiscarded>(_onDiscarded);
    on<RideUnitsToggled>(_onUnitsToggled);
    on<RideWeightChanged>(_onWeightChanged);
    on<RideAutoPauseToggled>(_onAutoPauseToggled);
    on<RideAnnounceDistanceToggled>(_onAnnounceDistanceToggled);
    on<RideAnnounceEventsToggled>(_onAnnounceEventsToggled);
    on<RideFullScreenToggled>(_onFullScreenToggled);
    on<RideErrorCleared>(_onErrorCleared);
    on<RideOpenSettingsRequested>(_onOpenSettingsRequested);
    on<RideLocationReceived>(_onLocationReceived);
    on<RideLocationStreamFailed>(_onLocationStreamFailed);
    on<RideTicked>(_onTicked);
    on<RideHeartRateReceived>(_onHeartRateReceived);
    on<RideSensorConnectionChanged>(_onSensorConnectionChanged);
    on<RideSensorConnectRequested>(_onSensorConnectRequested);
    on<RideSensorDisconnectRequested>(_onSensorDisconnectRequested);

    // The BLE sensor connection is independent of ride recording — a rider
    // may pair it from Settings before ever starting a ride — so these
    // subscribe for the bloc's whole lifetime rather than per-ride.
    _heartRateSub = _repository.heartRateStream.listen(
      (reading) => add(RideHeartRateReceived(reading)),
    );
    _sensorConnectionSub = _repository.sensorConnectionState.listen(
      (connected) => add(RideSensorConnectionChanged(connected)),
    );
  }

  final RideRepository _repository;
  final DateTime Function() _now;

  int? _startedAtMs;
  Duration _accumulatedDuration = Duration.zero;
  DateTime? _segmentStartTime;
  double? _lastElevationAnchor;
  DateTime? _lastNotificationUpdate;
  DateTime? _lastAcceptedFixAt;
  int _consecutiveWeakFixes = 0;
  TrackPoint? _lastRawPoint;

  /// A fix rejected as an impossible jump from [_lastRawPoint]. If the next
  /// fix agrees with it, the anchor was the bad fix and tracking re-anchors.
  TrackPoint? _rejectedJumpFix;

  /// The latest standing-still fix since [_lastRawPoint]. While the rider is
  /// stopped the anchor stays at their last moving fix, so the first fix
  /// after a stop spans the whole stop: riding time is counted only from
  /// here, and pulling away is judged by speed since here. (A gap with no
  /// fixes at all, like a tunnel, still counts in full: the rider was moving
  /// through it.)
  TrackPoint? _lastStationaryFix;
  Timer? _ticker;
  StreamSubscription<TrackPoint>? _locationSub;
  StreamSubscription<HeartRateReading>? _heartRateSub;
  StreamSubscription<bool>? _sensorConnectionSub;
  final GpsKalmanFilter _gpsFilter = GpsKalmanFilter();
  double _riderWeightKg = 75.0;
  int _heartRateSampleSum = 0;
  int _heartRateSampleCount = 0;

  // Auto-pause bookkeeping. While auto-paused, [_lastRawPoint] stays fixed
  // as the spot the rider stopped at, and fixes are compared against it.
  DateTime? _lastMovingAt;
  TrackPoint? _lastAutoPausedFix;
  int _consecutiveMovingFixesWhilePaused = 0;

  static const notificationsOffMessage =
      'Notifications are off, so ride status won\'t show outside the app.';

  static const _staleFixTimeout = Duration(seconds: 5);
  static const _weakSignalThreshold = 3;

  /// How long fresh fixes must show the rider standing still before the ride
  /// auto-pauses (Strava's phone app uses about the same).
  static const autoPauseDelay = Duration(seconds: 10);

  /// Moving fixes in a row needed to auto-resume, so a shuffle at the curb
  /// or a burst of GPS drift doesn't flick the ride back on.
  static const autoResumeFixesRequired = 2;

  /// Minimum distance from the stop point before movement counts as real.
  static const _autoResumeMinDistanceM = 10.0;

  Duration _currentElapsed() {
    if (state.status == RideStatus.recording && _segmentStartTime != null) {
      return _accumulatedDuration + _now().difference(_segmentStartTime!);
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
    try {
      _riderWeightKg = await _repository.getRiderWeightKg();
      emit(state.copyWith(riderWeightKg: _riderWeightKg));
    } catch (_) {
      // Keep the default rider weight if settings read fails.
    }
    try {
      final autoPause = await _repository.getAutoPauseEnabled();
      emit(state.copyWith(autoPauseEnabled: autoPause));
    } catch (_) {
      // Keep auto-pause on (the default) if settings read fails.
    }
    try {
      final distance = await _repository.getAnnounceDistance();
      final events = await _repository.getAnnounceEvents();
      emit(state.copyWith(announceDistance: distance, announceEvents: events));
    } catch (_) {
      // Keep announcements on (the default) if settings read fails.
    }
  }

  void _onActivityTypeChanged(
    RideActivityTypeChanged event,
    Emitter<RideState> emit,
  ) {
    if (state.status != RideStatus.idle) return;
    emit(state.copyWith(activityType: event.activityType));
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

    // On Android 13+ the ride notification (and its Live Update) is hidden
    // entirely without this permission. Ask now; the ride records either way.
    var notificationsOff = false;
    try {
      notificationsOff = !await _repository.checkNotificationPermission() &&
          !await _repository.requestNotificationPermission();
    } catch (_) {
      // Unknown: don't nag.
    }

    _resetInternalTracking();
    _startedAtMs = _now().millisecondsSinceEpoch;
    _segmentStartTime = _now();
    _lastMovingAt = _now();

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
        riderWeightKg: state.riderWeightKg,
        isSensorConnected: state.isSensorConnected,
        activityType: state.activityType,
        autoPauseEnabled: state.autoPauseEnabled,
        announceDistance: state.announceDistance,
        announceEvents: state.announceEvents,
        errorMessage: notificationsOff ? notificationsOffMessage : null,
      ),
    );
  }

  Future<void> _onPaused(RidePaused event, Emitter<RideState> emit) async {
    if (state.status != RideStatus.recording) return;
    if (_segmentStartTime != null) {
      _accumulatedDuration += _now().difference(_segmentStartTime!);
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
    _segmentStartTime = _now();
    _lastMovingAt = _now();
    _clearAutoPauseTracking();
    // Start the route fresh from the next fix: measuring from the point where
    // the ride paused would count the whole pause as moving time.
    _lastRawPoint = null;
    _lastStationaryFix = null;
    _rejectedJumpFix = null;
    try {
      await _repository.resumeTracking();
    } catch (e) {
      emit(state.copyWith(errorMessage: e.toString()));
    }
    _startTicker();
    emit(state.copyWith(status: RideStatus.recording, isAutoPaused: false));
  }

  /// Pauses because fresh fixes show the rider has stood still for
  /// [autoPauseDelay]. GPS keeps running so [_onAutoPausedFix] can resume.
  void _autoPause(Emitter<RideState> emit) {
    if (_segmentStartTime != null) {
      _accumulatedDuration += _now().difference(_segmentStartTime!);
      _segmentStartTime = null;
    }
    _stopTicker();
    _clearAutoPauseTracking();
    unawaited(_repository.autoPauseTracking());
    emit(
      state.copyWith(
        status: RideStatus.paused,
        isAutoPaused: true,
        currentSpeedMps: 0.0,
        elapsedDuration: _accumulatedDuration,
      ),
    );
  }

  bool _shouldAutoPause() {
    if (!state.autoPauseEnabled || state.status != RideStatus.recording) {
      return false;
    }
    final lastFix = _lastAcceptedFixAt;
    final lastMoving = _lastMovingAt;
    if (_lastRawPoint == null || lastFix == null || lastMoving == null) {
      return false;
    }
    final now = _now();
    // Only a fresh fix proves the rider is standing still; with no fixes
    // (a tunnel, lost signal) the ride keeps running instead.
    if (now.difference(lastFix) > _staleFixTimeout) return false;
    return now.difference(lastMoving) >= autoPauseDelay;
  }

  /// Handles a fix while auto-paused: resumes once enough fixes in a row
  /// show the rider has really moved away from where they stopped.
  void _onAutoPausedFix(TrackPoint raw, Emitter<RideState> emit) {
    if (raw.lat.isNaN ||
        raw.lon.isNaN ||
        raw.lat < -90.0 ||
        raw.lat > 90.0 ||
        raw.lon < -180.0 ||
        raw.lon > 180.0 ||
        raw.accuracy < 0.0 ||
        raw.accuracy > 25.0) {
      _consecutiveMovingFixesWhilePaused = 0;
      return;
    }
    final stopPoint = _lastRawPoint;
    if (stopPoint == null) return;

    final isCycling = state.activityType == ActivityType.cycling;
    final minSpeed = isCycling ? 1.2 : runWalkMinSpeedMps;
    final maxSpeed = isCycling ? 35.0 : runWalkMaxSpeedMps;

    final fromStopM = haversineMeters(stopPoint.lat, stopPoint.lon, raw.lat, raw.lon);
    final prev = _lastAutoPausedFix;
    var impliedSpeed = 0.0;
    if (prev != null) {
      final dtSec = (raw.timestampMs - prev.timestampMs) / 1000.0;
      if (dtSec > 0) {
        impliedSpeed = haversineMeters(prev.lat, prev.lon, raw.lat, raw.lon) / dtSec;
      }
    }
    _lastAutoPausedFix = raw;

    final reportedSpeedOk =
        raw.hasSpeed && raw.speedMps >= minSpeed && raw.speedMps <= maxSpeed;
    final impliedSpeedOk = impliedSpeed >= minSpeed && impliedSpeed <= maxSpeed;
    final isMoving = fromStopM >= math.max(_autoResumeMinDistanceM, raw.accuracy) &&
        (reportedSpeedOk || impliedSpeedOk);
    _consecutiveMovingFixesWhilePaused =
        isMoving ? _consecutiveMovingFixesWhilePaused + 1 : 0;

    if (_consecutiveMovingFixesWhilePaused < autoResumeFixesRequired) {
      emit(state.copyWith(lastAccuracyMeters: raw.accuracy, isWeakSignal: false));
      return;
    }

    // Resume. The distance from the stop point is real riding, so it counts,
    // but the pause itself adds no moving time or calories.
    final now = _now();
    _segmentStartTime = now;
    _lastMovingAt = now;
    _lastAcceptedFixAt = now;
    _lastRawPoint = raw;
    _lastStationaryFix = null;
    _rejectedJumpFix = null;
    _clearAutoPauseTracking();
    unawaited(_repository.resumeTracking());
    _startTicker();

    final smoothed = _gpsFilter.smooth(raw.lat, raw.lon, raw.accuracy, raw.timestampMs);
    final validSpeed = reportedSpeedOk ? raw.speedMps : 0.0;
    emit(
      state.copyWith(
        status: RideStatus.recording,
        isAutoPaused: false,
        points: List.unmodifiable([
          ...state.points,
          TrackPoint(
            lat: smoothed.lat,
            lon: smoothed.lon,
            altitude: raw.altitude,
            speedMps: raw.speedMps,
            accuracy: raw.accuracy,
            timestampMs: raw.timestampMs,
            verticalAccuracy: raw.verticalAccuracy,
            speedAccuracy: raw.speedAccuracy,
          ),
        ]),
        distanceMeters: state.distanceMeters + fromStopM,
        currentSpeedMps: validSpeed,
        maxSpeedMps: math.max(state.maxSpeedMps, validSpeed),
        lastAccuracyMeters: raw.accuracy,
        isWeakSignal: false,
      ),
    );
  }

  void _clearAutoPauseTracking() {
    _lastAutoPausedFix = null;
    _consecutiveMovingFixesWhilePaused = 0;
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

    final endedAtMs = _now().millisecondsSinceEpoch;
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
        elevationLossMeters: state.elevationLossMeters,
        caloriesKcal: state.caloriesKcal,
        movingDurationMs: state.movingDurationMs,
        avgHeartRateBpm: state.avgHeartRateBpm?.round(),
        maxHeartRateBpm: state.maxHeartRateBpm,
        activityType: state.activityType,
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
          elevationLossMeters: ride.elevationLossMeters,
          caloriesKcal: ride.caloriesKcal,
          movingDurationMs: ride.movingDurationMs,
          avgHeartRateBpm: ride.avgHeartRateBpm,
          maxHeartRateBpm: ride.maxHeartRateBpm,
          activityType: ride.activityType,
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
        riderWeightKg: state.riderWeightKg,
        lastSavedRide: savedRide,
        errorMessage: saveError,
        isSensorConnected: state.isSensorConnected,
        activityType: state.activityType,
        autoPauseEnabled: state.autoPauseEnabled,
        announceDistance: state.announceDistance,
        announceEvents: state.announceEvents,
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
        riderWeightKg: state.riderWeightKg,
        isSensorConnected: state.isSensorConnected,
        activityType: state.activityType,
        autoPauseEnabled: state.autoPauseEnabled,
        announceDistance: state.announceDistance,
        announceEvents: state.announceEvents,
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

  Future<void> _onWeightChanged(
    RideWeightChanged event,
    Emitter<RideState> emit,
  ) async {
    _riderWeightKg = event.weightKg;
    emit(state.copyWith(riderWeightKg: event.weightKg));
    try {
      await _repository.setRiderWeightKg(event.weightKg);
    } catch (_) {
      // Keep the in-memory weight even if persistence fails.
    }
  }

  Future<void> _onAutoPauseToggled(
    RideAutoPauseToggled event,
    Emitter<RideState> emit,
  ) async {
    final enabled = !state.autoPauseEnabled;
    emit(state.copyWith(autoPauseEnabled: enabled));
    // Turning it off mid-stop means the rider wants the clock running again.
    if (!enabled && state.isAutoPaused) add(const RideResumed());
    try {
      await _repository.setAutoPauseEnabled(enabled);
    } catch (_) {
      // Keep the in-memory setting even if persistence fails.
    }
  }

  Future<void> _onAnnounceDistanceToggled(
    RideAnnounceDistanceToggled event,
    Emitter<RideState> emit,
  ) async {
    final enabled = !state.announceDistance;
    emit(state.copyWith(announceDistance: enabled));
    await _repository.setAnnounceDistance(enabled);
  }

  Future<void> _onAnnounceEventsToggled(
    RideAnnounceEventsToggled event,
    Emitter<RideState> emit,
  ) async {
    final enabled = !state.announceEvents;
    emit(state.copyWith(announceEvents: enabled));
    await _repository.setAnnounceEvents(enabled);
  }

  /// Every state change passes through here, so announcements cover all the
  /// ways a ride can start, pause or end without each handler knowing.
  @override
  void onChange(Change<RideState> change) {
    super.onChange(change);
    final prev = change.currentState;
    final next = change.nextState;
    if (next.announceEvents && prev.status != next.status) {
      _speak(_statusAnnouncement(prev, next));
    }
    if (next.announceDistance &&
        next.status == RideStatus.recording &&
        next.distanceMeters > prev.distanceMeters) {
      // Both counts use the current unit, so switching km/mi mid-ride never
      // counts as progress.
      final units = wholeUnits(next.distanceMeters, isMetric: next.isMetric);
      if (units > wholeUnits(prev.distanceMeters, isMetric: next.isMetric)) {
        _speak(
          distanceAnnouncement(
            units: units,
            elapsed: next.elapsedDuration,
            avgSpeedMps: next.avgSpeedMps,
            isMetric: next.isMetric,
          ),
        );
      }
    }
  }

  String _statusAnnouncement(RideState prev, RideState next) {
    final type = next.activityType;
    switch (next.status) {
      case RideStatus.recording:
        return momentAnnouncement(
          prev.status == RideStatus.idle ? RideMoment.started : RideMoment.resumed,
          type,
        );
      case RideStatus.paused:
        return momentAnnouncement(
          next.isAutoPaused ? RideMoment.autoPaused : RideMoment.paused,
          type,
        );
      case RideStatus.idle:
        final ride = next.lastSavedRide;
        if (ride == null) {
          return momentAnnouncement(
            next.errorMessage == null ? RideMoment.discarded : RideMoment.saveFailed,
            type,
          );
        }
        return finishedAnnouncement(
          type: type,
          distanceMeters: ride.distanceMeters,
          duration: Duration(milliseconds: ride.durationMs),
          avgSpeedMps: ride.avgSpeedMps,
          isMetric: next.isMetric,
        );
    }
  }

  void _speak(String text) => unawaited(_repository.speak(text));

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
    if (_shouldAutoPause()) {
      _autoPause(emit);
      return;
    }
    var next = state.copyWith(elapsedDuration: _currentElapsed());
    if (state.currentSpeedMps > 0.0 &&
        _lastAcceptedFixAt != null &&
        _now().difference(_lastAcceptedFixAt!) > _staleFixTimeout) {
      next = next.copyWith(currentSpeedMps: 0.0);
    }
    emit(next);
  }

  void _onLocationReceived(RideLocationReceived event, Emitter<RideState> emit) {
    if (state.status == RideStatus.paused && state.isAutoPaused) {
      _onAutoPausedFix(event.point, emit);
      return;
    }
    if (state.status != RideStatus.recording) return;
    final raw = event.point;

    // Reject malformed, out-of-range, or negative-accuracy coordinates.
    if (raw.lat.isNaN ||
        raw.lon.isNaN ||
        raw.lat < -90.0 ||
        raw.lat > 90.0 ||
        raw.lon < -180.0 ||
        raw.lon > 180.0 ||
        raw.accuracy < 0.0) {
      return;
    }

    // Discard low-accuracy GPS fixes to prevent wild distance jumps, but
    // surface a "weak signal" flag after a run of them instead of silently
    // freezing the last good reading forever.
    if (raw.accuracy > 25.0) {
      _consecutiveWeakFixes++;
      emit(
        state.copyWith(
          lastAccuracyMeters: raw.accuracy,
          isWeakSignal: _consecutiveWeakFixes >= _weakSignalThreshold,
        ),
      );
      return;
    }
    _consecutiveWeakFixes = 0;

    final isCycling = state.activityType == ActivityType.cycling;
    // Cycling and run/walk sit on very different speed ranges, so each gets
    // its own drift/teleport filter thresholds rather than one compromise
    // range that would either reject real walking or admit GPS noise as
    // "movement" for a stationary cyclist.
    final minMovementSpeedMps = isCycling ? 1.2 : runWalkMinSpeedMps;
    final maxMovementSpeedMps = isCycling ? 35.0 : runWalkMaxSpeedMps;

    // Distance/movement math always runs on the raw fix — smoothing is
    // applied only to the point stored for the route trace/GPX export below,
    // so a damped position can never under- or over-count real distance.
    var distance = state.distanceMeters;
    var calories = state.caloriesKcal;
    var movingDurationMs = state.movingDurationMs;
    final prevRaw = _lastRawPoint;
    if (prevRaw != null) {
      final segmentM = haversineMeters(prevRaw.lat, prevRaw.lon, raw.lat, raw.lon);
      final dtSec = (raw.timestampMs - prevRaw.timestampMs) / 1000.0;
      final impliedSpeed = dtSec > 0 ? segmentM / dtSec : 0.0;
      final minMoveM = math.max(3.0, math.min(8.0, raw.accuracy * 0.4));

      if (dtSec > 0 && impliedSpeed > maxMovementSpeedMps) {
        final rejected = _rejectedJumpFix;
        if (rejected != null && _agrees(rejected, raw, maxMovementSpeedMps)) {
          // Two fixes in a row agree with each other but not with the
          // anchor: the anchor was the bad fix. Restart from the earlier of
          // the two (no distance for the jump), then handle this fix
          // normally so the stretch between them still counts.
          _reanchor(rejected, emit);
          _onLocationReceived(event, emit);
          return;
        }
        _rejectedJumpFix = raw;
        emit(state.copyWith(lastAccuracyMeters: raw.accuracy, isWeakSignal: false));
        return;
      }
      _rejectedJumpFix = null;

      // Speed since the rider stopped, not since their last moving fix:
      // after a long stop the latter is diluted by the stop, and pulling
      // away would go unnoticed for many seconds on phones that don't
      // report a real speed.
      final stopFix = _lastStationaryFix;
      final sinceStopSec =
          stopFix == null ? 0.0 : (raw.timestampMs - stopFix.timestampMs) / 1000.0;
      final recentSpeed = stopFix != null && sinceStopSec > 0
          ? haversineMeters(stopFix.lat, stopFix.lon, raw.lat, raw.lon) / sinceStopSec
          : impliedSpeed;
      final isMoving = segmentM >= minMoveM &&
          (raw.speedMps >= minMovementSpeedMps || recentSpeed >= minMovementSpeedMps);
      if (!isMoving) {
        // Stationary GPS drift: clamp speed to 0 and do not append drifted point.
        _lastAcceptedFixAt = _now();
        // Below the movement threshold isn't always stopped: at walking pace
        // one second covers less than the minimum step. Only a fix whose
        // reported and implied speed both say "not moving" marks a stop.
        if (raw.speedMps < minMovementSpeedMps && recentSpeed < minMovementSpeedMps) {
          _lastStationaryFix = raw;
        }
        emit(
          state.copyWith(
            currentSpeedMps: 0.0,
            lastAccuracyMeters: raw.accuracy,
            isWeakSignal: false,
          ),
        );
        _maybeUpdateNotification(0.0, state.distanceMeters);
        return;
      }
      // At running/walking speeds, position noise is often comparable to or
      // larger than the actual per-fix displacement, so summing raw position
      // deltas can double-or-worse-count distance from jitter alone. The
      // provider's Doppler-derived speed has much lower noise at these
      // speeds, so prefer integrating that over dt whenever both fixes have
      // a real (non-fallback) speed reading with sane accuracy; otherwise
      // fall back to the position delta exactly as before.
      final speedAccuracyOk =
          raw.speedAccuracy == null || raw.speedAccuracy! <= 1.5;
      // isMoving already proved real movement from position alone, so an
      // exact 0.0 here — floating-point sensor noise means a genuine Doppler
      // reading while moving is never precisely zero — means this provider's
      // "hasSpeed" is a non-informative default rather than a real reading;
      // trust the position delta instead of silently dropping the distance.
      // Time actually spent riding: since the last standing-still fix if
      // the rider stopped since the anchor, otherwise the whole gap.
      var ridingSec = stopFix != null && stopFix.timestampMs > prevRaw.timestampMs
          ? math.max(0.0, sinceStopSec)
          : dtSec;
      // No standing-still fixes may arrive during a stop (Android can hold
      // fixes back until the rider moves). Over a longer gap, moving far
      // less than speed × gap means most of it was spent stopped: count
      // only the time needed to cover the distance actually moved. A real
      // signal gap while riding (a tunnel) still moves about speed × gap.
      if (ridingSec > 3 &&
          raw.speedMps >= minMovementSpeedMps &&
          segmentM < 0.5 * raw.speedMps * ridingSec) {
        ridingSec = segmentM / raw.speedMps;
      }
      final useSpeedIntegration = raw.hasSpeed &&
          prevRaw.hasSpeed &&
          speedAccuracyOk &&
          ridingSec > 0 &&
          raw.speedMps > 0.0;
      distance += useSpeedIntegration ? raw.speedMps * ridingSec : segmentM;

      if (ridingSec > 0) {
        final speedForEffort = ridingSec < dtSec
            ? (raw.speedMps > 0 ? raw.speedMps : math.min(recentSpeed, maxMovementSpeedMps))
            : (impliedSpeed > 0 ? impliedSpeed : raw.speedMps);
        if (isCycling) {
          final gradePercent = (raw.altitude - prevRaw.altitude) / segmentM * 100.0;
          final powerWatts = estimatedPowerWatts(
            speedMps: speedForEffort,
            gradePercent: gradePercent,
            riderMassKg: _riderWeightKg,
          );
          calories += caloriesFromWatts(powerWatts, ridingSec);
        } else {
          final met = metFromSpeed(speedForEffort);
          calories += caloriesFromMet(met, _riderWeightKg, ridingSec);
        }
        movingDurationMs += (ridingSec * 1000).round();
      }
    }

    final validSpeed = raw.speedMps >= minMovementSpeedMps &&
            raw.speedMps <= maxMovementSpeedMps
        ? raw.speedMps
        : 0.0;

    var maxSpeed = state.maxSpeedMps;
    if (prevRaw != null && validSpeed > maxSpeed) {
      maxSpeed = validSpeed;
    }

    var elevationGain = state.elevationGainMeters;
    var elevationLoss = state.elevationLossMeters;
    // Only trust altitude deltas when vertical accuracy is known-good (or
    // unreported, for devices/providers that never fill it in).
    final verticalAccuracyOk =
        raw.verticalAccuracy == null || raw.verticalAccuracy! <= 12.0;
    if (verticalAccuracyOk) {
      if (_lastElevationAnchor == null) {
        _lastElevationAnchor = raw.altitude;
      } else {
        final diff = raw.altitude - _lastElevationAnchor!;
        // 2m deadband prevents residual GPS altitude noise from inflating gain/loss.
        if (diff >= 2.0) {
          elevationGain += diff;
          _lastElevationAnchor = raw.altitude;
        } else if (diff <= -2.0) {
          elevationLoss += -diff;
          _lastElevationAnchor = raw.altitude;
        }
      }
    }

    _lastRawPoint = raw;
    _lastStationaryFix = null;
    _lastAcceptedFixAt = _now();
    _lastMovingAt = _now();

    // Smoothed lat/lon only, for a visually cleaner stored route trace and
    // GPX export — all stats above already used the raw fix.
    final smoothedPos = _gpsFilter.smooth(raw.lat, raw.lon, raw.accuracy, raw.timestampMs);
    final displayPoint = TrackPoint(
      lat: smoothedPos.lat,
      lon: smoothedPos.lon,
      altitude: raw.altitude,
      speedMps: raw.speedMps,
      accuracy: raw.accuracy,
      timestampMs: raw.timestampMs,
      verticalAccuracy: raw.verticalAccuracy,
      speedAccuracy: raw.speedAccuracy,
    );

    emit(
      state.copyWith(
        points: List.unmodifiable([...state.points, displayPoint]),
        distanceMeters: distance,
        currentSpeedMps: validSpeed,
        maxSpeedMps: maxSpeed,
        elevationGainMeters: elevationGain,
        elevationLossMeters: elevationLoss,
        caloriesKcal: calories,
        movingDurationMs: movingDurationMs,
        lastAccuracyMeters: raw.accuracy,
        isWeakSignal: false,
      ),
    );

    _maybeUpdateNotification(validSpeed, distance);
  }

  /// Refreshes the ride notification at most every 3s. The chip text (the
  /// Live Update in the status bar or island) is whole-number speed, short
  /// enough to fit, such as "18 km/h".
  void _maybeUpdateNotification(double speedMps, double distanceMeters) {
    final now = _now();
    if (_lastNotificationUpdate != null &&
        now.difference(_lastNotificationUpdate!).inSeconds < 3) {
      return;
    }
    _lastNotificationUpdate = now;
    final isMetric = state.isMetric;
    final speed = RideUnits.speedValue(speedMps, isMetric: isMetric);
    final spdUnit = RideUnits.speedUnit(isMetric: isMetric);
    final dist = RideUnits.distanceValue(distanceMeters, isMetric: isMetric);
    final distUnit = RideUnits.distanceUnit(isMetric: isMetric);
    final chipSpeed = (isMetric ? speedMps * 3.6 : speedMps * 2.23693629).round();
    unawaited(
      _repository.updateLiveNotification(
        '$speed $spdUnit • $dist $distUnit',
        chipText: '$chipSpeed $spdUnit',
      ),
    );
  }

  /// Whether [b] is a plausible next fix after [a].
  bool _agrees(TrackPoint a, TrackPoint b, double maxSpeedMps) {
    final dtSec = (b.timestampMs - a.timestampMs) / 1000.0;
    if (dtSec <= 0) return false;
    return haversineMeters(a.lat, a.lon, b.lat, b.lon) / dtSec <= maxSpeedMps;
  }

  /// Drops the bad anchor and restarts tracking from [raw], adding no
  /// distance. If the bad anchor was the only point of the route, it is
  /// replaced so the map doesn't start with a line from a wrong position.
  void _reanchor(TrackPoint raw, Emitter<RideState> emit) {
    _rejectedJumpFix = null;
    _lastRawPoint = raw;
    _lastStationaryFix = null;
    _lastAcceptedFixAt = _now();
    _lastElevationAnchor = null;
    _gpsFilter.reset();
    final smoothed = _gpsFilter.smooth(raw.lat, raw.lon, raw.accuracy, raw.timestampMs);
    final point = TrackPoint(
      lat: smoothed.lat,
      lon: smoothed.lon,
      altitude: raw.altitude,
      speedMps: raw.speedMps,
      accuracy: raw.accuracy,
      timestampMs: raw.timestampMs,
      verticalAccuracy: raw.verticalAccuracy,
      speedAccuracy: raw.speedAccuracy,
    );
    emit(
      state.copyWith(
        points: List.unmodifiable(
          state.points.length <= 1 ? [point] : [...state.points, point],
        ),
        lastAccuracyMeters: raw.accuracy,
        isWeakSignal: false,
      ),
    );
  }

  void _onHeartRateReceived(
    RideHeartRateReceived event,
    Emitter<RideState> emit,
  ) {
    final bpm = event.reading.bpm;
    var next = state.copyWith(currentHeartRateBpm: bpm);
    if (state.status == RideStatus.recording) {
      _heartRateSampleSum += bpm;
      _heartRateSampleCount++;
      final avg = _heartRateSampleSum / _heartRateSampleCount;
      final max = bpm > (state.maxHeartRateBpm ?? 0) ? bpm : state.maxHeartRateBpm;
      next = next.copyWith(avgHeartRateBpm: avg, maxHeartRateBpm: max);
    }
    emit(next);
  }

  void _onSensorConnectionChanged(
    RideSensorConnectionChanged event,
    Emitter<RideState> emit,
  ) {
    emit(
      state.copyWith(
        isSensorConnected: event.connected,
        clearCurrentHeartRate: !event.connected,
      ),
    );
  }

  Future<void> _onSensorConnectRequested(
    RideSensorConnectRequested event,
    Emitter<RideState> emit,
  ) async {
    try {
      var hasPerm = await _repository.checkBlePermission();
      if (!hasPerm) {
        hasPerm = await _repository.requestBlePermission();
      }
      if (!hasPerm) {
        emit(state.copyWith(errorMessage: 'Bluetooth permission is required to pair a sensor.'));
        return;
      }
      await _repository.connectSensor(event.address);
    } catch (e) {
      emit(state.copyWith(errorMessage: 'Could not connect to sensor: $e'));
    }
  }

  Future<void> _onSensorDisconnectRequested(
    RideSensorDisconnectRequested event,
    Emitter<RideState> emit,
  ) async {
    try {
      await _repository.disconnectSensor();
    } catch (_) {
      // Non-fatal; connection-state stream will reflect reality regardless.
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
    _lastAcceptedFixAt = null;
    _consecutiveWeakFixes = 0;
    _lastRawPoint = null;
    _rejectedJumpFix = null;
    _lastStationaryFix = null;
    _gpsFilter.reset();
    _heartRateSampleSum = 0;
    _heartRateSampleCount = 0;
    _lastMovingAt = null;
    _clearAutoPauseTracking();
  }

  @override
  Future<void> close() async {
    _stopTicker();
    await _locationSub?.cancel();
    await _heartRateSub?.cancel();
    await _sensorConnectionSub?.cancel();
    return super.close();
  }
}
