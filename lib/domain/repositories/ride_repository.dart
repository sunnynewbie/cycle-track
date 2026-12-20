import 'dart:typed_data';

import '../entities/heart_rate_reading.dart';
import '../entities/ride.dart';

enum LocationReadinessIssue { permissionDenied, gpsDisabled }

/// Whether the ride notification can appear as an Android 16+ Live Update
/// (status-bar chip, Samsung Now Bar, OnePlus Live Alerts and similar).
enum LiveUpdatesStatus { allowed, blocked, unsupported }

class LocationReadinessException implements Exception {
  const LocationReadinessException(this.issue, this.message);

  final LocationReadinessIssue issue;
  final String message;

  @override
  String toString() => message;
}

/// Contract for native GPS tracking, OS settings, and local ride persistence.
abstract class RideRepository {
  Future<bool> ensureLocationReady();
  Future<bool> checkLocationPermission();
  Future<bool> requestLocationPermission();
  Future<bool> checkNotificationPermission();
  Future<bool> requestNotificationPermission();
  Future<bool> isGpsEnabled();
  Future<void> openLocationSettings();
  Future<void> openAppSettings();
  Future<void> startTracking();
  Future<void> pauseTracking();
  /// Pauses the ride clock while keeping GPS running, so the app can detect
  /// the rider moving again and resume by itself.
  Future<void> autoPauseTracking();
  Future<void> resumeTracking();
  Future<void> stopTracking();
  /// [chipText] is the short text for the Live Update chip, such as
  /// "18 km/h"; null shows the ride timer there instead.
  Future<void> updateLiveNotification(String summary, {String? chipText});
  Future<LiveUpdatesStatus> getLiveUpdatesStatus();
  Future<void> openLiveUpdatesSettings();
  Future<void> shareGpx(
    String fileName,
    String content, {
    String mimeType = 'application/gpx+xml',
  });
  Future<void> shareImage(String fileName, Uint8List bytes);
  Future<void> saveImage(String fileName, Uint8List bytes);
  Stream<TrackPoint> get locationStream;

  Future<bool> getIsMetric();
  Future<void> setIsMetric(bool isMetric);

  /// Rider weight in kilograms, used to estimate power/calories. Defaults to
  /// 75kg (a rough population average) until the rider sets their own.
  Future<double> getRiderWeightKg();
  Future<void> setRiderWeightKg(double weightKg);

  /// Whether the ride pauses by itself when the rider stops and resumes when
  /// they move again. On by default.
  Future<bool> getAutoPauseEnabled();
  Future<void> setAutoPauseEnabled(bool enabled);

  /// Whether each completed kilometer or mile is read aloud. On by default.
  Future<bool> getAnnounceDistance();
  Future<void> setAnnounceDistance(bool enabled);

  /// Whether start, pause, resume and finish are read aloud. On by default.
  Future<bool> getAnnounceEvents();
  Future<void> setAnnounceEvents(bool enabled);

  /// Says [text] aloud. False if the phone has no working speech engine.
  Future<bool> speak(String text);

  Future<int> saveRide(Ride ride, List<TrackPoint> points);
  Future<List<Ride>> listRides();
  Future<List<TrackPoint>> getRidePoints(int rideId);

  /// The shape of a ride's route, for drawing it small in a list.
  Future<RouteOutline> getRouteOutline(int rideId);
  Future<void> deleteRide(int rideId);

  // --- BLE heart-rate sensor ---
  Future<bool> checkBlePermission();
  Future<bool> requestBlePermission();
  Future<bool> isBluetoothEnabled();
  Future<void> startSensorScan();
  Future<void> stopSensorScan();
  Future<void> connectSensor(String address);
  Future<void> disconnectSensor();
  Future<String?> getConnectedSensorAddress();
  Stream<BleSensorDevice> get sensorScanResults;
  Stream<HeartRateReading> get heartRateStream;
  Stream<bool> get sensorConnectionState;
}
