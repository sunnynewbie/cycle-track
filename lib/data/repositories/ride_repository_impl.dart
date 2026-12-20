import 'dart:typed_data';

import '../../domain/entities/heart_rate_reading.dart';
import '../../domain/entities/ride.dart';
import '../../domain/repositories/ride_repository.dart';
import '../datasources/ble_heart_rate_channel.dart';
import '../datasources/native_tracking_channel.dart';
import '../datasources/ride_database.dart';

class RideRepositoryImpl implements RideRepository {
  RideRepositoryImpl({
    NativeTrackingChannel? channel,
    RideDatabase? database,
    BleHeartRateChannel? bleChannel,
  })  : _channel = channel ?? NativeTrackingChannel(),
        _database = database ?? RideDatabase.instance,
        _bleChannel = bleChannel ?? BleHeartRateChannel();

  static const _isMetricKey = 'is_metric';
  static const _riderWeightKgKey = 'rider_weight_kg';
  static const _defaultRiderWeightKg = 75.0;
  static const _autoPauseKey = 'auto_pause';
  static const _announceDistanceKey = 'announce_distance';
  static const _announceEventsKey = 'announce_events';

  final NativeTrackingChannel _channel;
  final RideDatabase _database;
  final BleHeartRateChannel _bleChannel;

  @override
  Future<bool> ensureLocationReady() async {
    var hasPerm = await _channel.checkPermissions();
    if (!hasPerm) {
      hasPerm = await _channel.requestPermissions();
    }
    if (!hasPerm) {
      throw const LocationReadinessException(
        LocationReadinessIssue.permissionDenied,
        'Location permission is required to track your ride.',
      );
    }
    final gpsEnabled = await _channel.isGpsEnabled();
    if (!gpsEnabled) {
      throw const LocationReadinessException(
        LocationReadinessIssue.gpsDisabled,
        'GPS is turned off. Enable Location Services to record.',
      );
    }
    return true;
  }

  @override
  Future<bool> checkLocationPermission() => _channel.checkPermissions();

  @override
  Future<bool> requestLocationPermission() => _channel.requestPermissions();

  @override
  Future<bool> checkNotificationPermission() => _channel.checkNotificationPermission();

  @override
  Future<bool> requestNotificationPermission() =>
      _channel.requestNotificationPermission();

  @override
  Future<bool> isGpsEnabled() => _channel.isGpsEnabled();

  @override
  Future<void> openLocationSettings() => _channel.openLocationSettings();

  @override
  Future<void> openAppSettings() => _channel.openAppSettings();

  @override
  Future<void> startTracking() => _channel.startTracking();

  @override
  Future<void> pauseTracking() => _channel.pauseTracking();

  @override
  Future<void> autoPauseTracking() => _channel.autoPauseTracking();

  @override
  Future<void> resumeTracking() => _channel.resumeTracking();

  @override
  Future<void> stopTracking() => _channel.stopTracking();

  @override
  Future<void> updateLiveNotification(String summary, {String? chipText}) =>
      _channel.updateNotification(summary, chip: chipText);

  @override
  Future<LiveUpdatesStatus> getLiveUpdatesStatus() async =>
      switch (await _channel.liveUpdatesStatus()) {
        'allowed' => LiveUpdatesStatus.allowed,
        'blocked' => LiveUpdatesStatus.blocked,
        _ => LiveUpdatesStatus.unsupported,
      };

  @override
  Future<void> openLiveUpdatesSettings() => _channel.openLiveUpdatesSettings();

  @override
  Future<void> shareGpx(
    String fileName,
    String content, {
    String mimeType = 'application/gpx+xml',
  }) =>
      _channel.shareGpx(fileName, content, mimeType: mimeType);

  @override
  Future<void> shareImage(String fileName, Uint8List bytes) =>
      _channel.shareImage(fileName, bytes);

  @override
  Future<void> saveImage(String fileName, Uint8List bytes) =>
      _channel.saveImage(fileName, bytes);

  @override
  Stream<TrackPoint> get locationStream => _channel.locationStream;

  @override
  Future<bool> getIsMetric() async {
    try {
      final raw = await _database.getSetting(_isMetricKey);
      if (raw == null) return true;
      return raw == 'true';
    } catch (_) {
      return true;
    }
  }

  @override
  Future<void> setIsMetric(bool isMetric) async {
    try {
      await _database.setSetting(_isMetricKey, isMetric.toString());
    } catch (_) {
      // Fallback: keep in-memory preference if DB write fails.
    }
  }

  @override
  Future<double> getRiderWeightKg() async {
    try {
      final raw = await _database.getSetting(_riderWeightKgKey);
      if (raw == null) return _defaultRiderWeightKg;
      return double.tryParse(raw) ?? _defaultRiderWeightKg;
    } catch (_) {
      return _defaultRiderWeightKg;
    }
  }

  @override
  Future<void> setRiderWeightKg(double weightKg) async {
    try {
      await _database.setSetting(_riderWeightKgKey, weightKg.toString());
    } catch (_) {
      // Fallback: keep in-memory preference if DB write fails.
    }
  }

  @override
  Future<bool> getAutoPauseEnabled() async {
    try {
      final raw = await _database.getSetting(_autoPauseKey);
      if (raw == null) return true;
      return raw == 'true';
    } catch (_) {
      return true;
    }
  }

  @override
  Future<void> setAutoPauseEnabled(bool enabled) async {
    try {
      await _database.setSetting(_autoPauseKey, enabled.toString());
    } catch (_) {
      // Fallback: keep in-memory preference if DB write fails.
    }
  }

  @override
  Future<bool> getAnnounceDistance() => _readSwitch(_announceDistanceKey);

  @override
  Future<void> setAnnounceDistance(bool enabled) =>
      _writeSwitch(_announceDistanceKey, enabled);

  @override
  Future<bool> getAnnounceEvents() => _readSwitch(_announceEventsKey);

  @override
  Future<void> setAnnounceEvents(bool enabled) =>
      _writeSwitch(_announceEventsKey, enabled);

  /// A saved on/off setting that is on until the rider turns it off.
  Future<bool> _readSwitch(String key) async {
    try {
      return await _database.getSetting(key) != 'false';
    } catch (_) {
      return true;
    }
  }

  Future<void> _writeSwitch(String key, bool enabled) async {
    try {
      await _database.setSetting(key, enabled.toString());
    } catch (_) {
      // Fallback: keep in-memory preference if DB write fails.
    }
  }

  @override
  Future<bool> speak(String text) => _channel.speak(text);

  @override
  Future<int> saveRide(Ride ride, List<TrackPoint> points) =>
      _database.insertRide(ride, points);

  @override
  Future<List<Ride>> listRides() => _database.listRides();

  @override
  Future<RouteOutline> getRouteOutline(int rideId) => _database.getRouteOutline(rideId);

  @override
  Future<List<TrackPoint>> getRidePoints(int rideId) =>
      _database.getRidePoints(rideId);

  @override
  Future<void> deleteRide(int rideId) => _database.deleteRide(rideId);

  @override
  Future<bool> checkBlePermission() => _bleChannel.checkPermissions();

  @override
  Future<bool> requestBlePermission() => _bleChannel.requestPermissions();

  @override
  Future<bool> isBluetoothEnabled() => _bleChannel.isBluetoothEnabled();

  @override
  Future<void> startSensorScan() => _bleChannel.startScan();

  @override
  Future<void> stopSensorScan() => _bleChannel.stopScan();

  @override
  Future<void> connectSensor(String address) => _bleChannel.connect(address);

  @override
  Future<void> disconnectSensor() => _bleChannel.disconnect();

  @override
  Future<String?> getConnectedSensorAddress() => _bleChannel.getConnectedAddress();

  @override
  Stream<BleSensorDevice> get sensorScanResults => _bleChannel.scanResults;

  @override
  Stream<HeartRateReading> get heartRateStream => _bleChannel.heartRateStream;

  @override
  Stream<bool> get sensorConnectionState => _bleChannel.connectionState;
}
