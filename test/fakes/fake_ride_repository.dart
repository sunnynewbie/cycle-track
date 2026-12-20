import 'dart:async';
import 'dart:typed_data';

import 'package:cycle_track/domain/entities/heart_rate_reading.dart';
import 'package:cycle_track/domain/entities/ride.dart';
import 'package:cycle_track/domain/repositories/ride_repository.dart';

/// In-memory [RideRepository] double shared by the unit tests and the
/// end-to-end user-journey tests, so both exercise the exact same fake
/// backend instead of drifting apart.
class FakeRideRepository implements RideRepository {
  final _controller = StreamController<TrackPoint>.broadcast();
  final List<Ride> _rides = [];
  final Map<int, List<TrackPoint>> _ridePoints = {};
  int _nextId = 1;
  bool storedIsMetric = true;
  double storedWeightKg = 75.0;
  bool storedAutoPause = true;
  bool storedAnnounceDistance = true;
  bool storedAnnounceEvents = true;

  /// Everything read aloud, in order.
  final List<String> spoken = [];

  /// When true, the phone has no speech engine.
  bool simulateNoSpeechEngine = false;

  /// Native tracking calls in order ('start', 'pause', 'autoPause', 'resume',
  /// 'stop'), so tests can check what the bloc asked the service to do.
  final List<String> trackingCalls = [];

  /// When true, [ensureLocationReady] throws as if location permission was
  /// denied — lets a test exercise the error-banner/"Open Settings" path.
  bool simulateLocationDenied = false;

  /// When true, notification permission is off and the request is refused,
  /// as when a rider denied it on Android 13+.
  bool simulateNotificationsDenied = false;
  int notificationPermissionRequests = 0;

  LiveUpdatesStatus liveUpdatesStatus = LiveUpdatesStatus.allowed;
  bool openedLiveUpdatesSettings = false;

  /// Every live-notification update, newest last.
  final List<({String summary, String? chipText})> notificationUpdates = [];

  @override
  Future<bool> ensureLocationReady() async {
    if (simulateLocationDenied) {
      throw const LocationReadinessException(
        LocationReadinessIssue.permissionDenied,
        'Location permission is required to track your ride.',
      );
    }
    return true;
  }

  @override
  Future<bool> checkLocationPermission() async => !simulateLocationDenied;

  @override
  Future<bool> requestLocationPermission() async => !simulateLocationDenied;

  @override
  Future<bool> checkNotificationPermission() async => !simulateNotificationsDenied;

  @override
  Future<bool> requestNotificationPermission() async {
    notificationPermissionRequests++;
    return !simulateNotificationsDenied;
  }

  @override
  Future<bool> isGpsEnabled() async => true;

  bool openedAppSettings = false;
  bool openedLocationSettings = false;

  @override
  Future<void> openLocationSettings() async {
    openedLocationSettings = true;
  }

  @override
  Future<void> openAppSettings() async {
    openedAppSettings = true;
  }

  @override
  Future<void> startTracking() async => trackingCalls.add('start');

  @override
  Future<void> pauseTracking() async => trackingCalls.add('pause');

  @override
  Future<void> autoPauseTracking() async => trackingCalls.add('autoPause');

  @override
  Future<void> resumeTracking() async => trackingCalls.add('resume');

  @override
  Future<void> stopTracking() async => trackingCalls.add('stop');

  @override
  Future<void> updateLiveNotification(String summary, {String? chipText}) async {
    notificationUpdates.add((summary: summary, chipText: chipText));
  }

  @override
  Future<LiveUpdatesStatus> getLiveUpdatesStatus() async => liveUpdatesStatus;

  @override
  Future<void> openLiveUpdatesSettings() async {
    openedLiveUpdatesSettings = true;
  }

  final List<({String fileName, String content, String mimeType})> sharedExports = [];

  @override
  Future<void> shareGpx(
    String fileName,
    String content, {
    String mimeType = 'application/gpx+xml',
  }) async {
    sharedExports.add((fileName: fileName, content: content, mimeType: mimeType));
  }

  final List<({String fileName, int byteCount})> sharedImages = [];
  final List<({String fileName, int byteCount})> savedImages = [];

  @override
  Future<void> saveImage(String fileName, Uint8List bytes) async {
    savedImages.add((fileName: fileName, byteCount: bytes.length));
  }

  @override
  Future<void> shareImage(String fileName, Uint8List bytes) async {
    sharedImages.add((fileName: fileName, byteCount: bytes.length));
  }

  @override
  Stream<TrackPoint> get locationStream => _controller.stream;

  void emitPoint(TrackPoint point) => _controller.add(point);

  @override
  Future<bool> getIsMetric() async => storedIsMetric;

  @override
  Future<void> setIsMetric(bool isMetric) async {
    storedIsMetric = isMetric;
  }

  @override
  Future<double> getRiderWeightKg() async => storedWeightKg;

  @override
  Future<void> setRiderWeightKg(double weightKg) async {
    storedWeightKg = weightKg;
  }

  @override
  Future<bool> getAutoPauseEnabled() async => storedAutoPause;

  @override
  Future<void> setAutoPauseEnabled(bool enabled) async {
    storedAutoPause = enabled;
  }

  @override
  Future<bool> getAnnounceDistance() async => storedAnnounceDistance;

  @override
  Future<void> setAnnounceDistance(bool enabled) async {
    storedAnnounceDistance = enabled;
  }

  @override
  Future<bool> getAnnounceEvents() async => storedAnnounceEvents;

  @override
  Future<void> setAnnounceEvents(bool enabled) async {
    storedAnnounceEvents = enabled;
  }

  @override
  Future<bool> speak(String text) async {
    if (simulateNoSpeechEngine) return false;
    spoken.add(text);
    return true;
  }

  @override
  Future<int> saveRide(Ride ride, List<TrackPoint> points) async {
    final id = _nextId++;
    final saved = Ride(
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
    _rides.add(saved);
    _ridePoints[id] = points;
    return id;
  }

  @override
  Future<List<Ride>> listRides() async =>
      List.unmodifiable(_rides.reversed); // newest first, like the real DB query.

  @override
  Future<List<TrackPoint>> getRidePoints(int rideId) async =>
      List.unmodifiable(_ridePoints[rideId] ?? const []);

  @override
  Future<RouteOutline> getRouteOutline(int rideId) async => [
        for (final p in _ridePoints[rideId] ?? const <TrackPoint>[])
          (lat: p.lat, lon: p.lon),
      ];

  @override
  Future<void> deleteRide(int rideId) async {
    _rides.removeWhere((r) => r.id == rideId);
    _ridePoints.remove(rideId);
  }

  Future<void> dispose() => Future.wait([
        _controller.close(),
        _heartRateController.close(),
        _connectionController.close(),
        _scanController.close(),
      ]);

  final _heartRateController = StreamController<HeartRateReading>.broadcast();
  final _connectionController = StreamController<bool>.broadcast();
  final _scanController = StreamController<BleSensorDevice>.broadcast();

  @override
  Future<bool> checkBlePermission() async => true;

  @override
  Future<bool> requestBlePermission() async => true;

  @override
  Future<bool> isBluetoothEnabled() async => true;

  @override
  Future<void> startSensorScan() async {}

  @override
  Future<void> stopSensorScan() async {}

  @override
  Future<void> connectSensor(String address) async {}

  @override
  Future<void> disconnectSensor() async {}

  @override
  Future<String?> getConnectedSensorAddress() async => null;

  @override
  Stream<BleSensorDevice> get sensorScanResults => _scanController.stream;

  @override
  Stream<HeartRateReading> get heartRateStream => _heartRateController.stream;

  @override
  Stream<bool> get sensorConnectionState => _connectionController.stream;
}
