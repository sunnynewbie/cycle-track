import 'package:flutter/services.dart';

import '../../domain/entities/heart_rate_reading.dart';

/// Native platform channel bridge to Android's BLE Heart Rate Service (0x180D)
/// scanner/connection, mirroring [NativeTrackingChannel]'s shape.
class BleHeartRateChannel {
  static const MethodChannel _method = MethodChannel('com.example.cycle_track/ble_sensors');
  static const EventChannel _scanEvents = EventChannel('com.example.cycle_track/ble_scan_stream');
  static const EventChannel _readingEvents = EventChannel('com.example.cycle_track/sensor_stream');

  Stream<BleSensorDevice>? _scanStream;
  Stream<HeartRateReading>? _readingStream;
  Stream<bool>? _connectionStream;

  Future<bool> checkPermissions() async {
    try {
      return await _method.invokeMethod<bool>('checkBlePermissions') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> requestPermissions() async {
    try {
      return await _method.invokeMethod<bool>('requestBlePermissions') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> isBluetoothEnabled() async {
    try {
      return await _method.invokeMethod<bool>('isBluetoothEnabled') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> startScan() async {
    try {
      await _method.invokeMethod<bool>('startScan');
    } on PlatformException {
      // Best-effort; surfaced to the rider via empty scan results.
    } on MissingPluginException {
      // No-op on platforms without BLE support.
    }
  }

  Future<void> stopScan() async {
    try {
      await _method.invokeMethod<bool>('stopScan');
    } catch (_) {
      // Non-fatal if scan already stopped.
    }
  }

  Future<void> connect(String address) async {
    try {
      await _method.invokeMethod<bool>('connect', {'address': address});
    } on PlatformException {
      // Connection failure surfaces as no further readings/connection events.
    } on MissingPluginException {
      // No-op on platforms without BLE support.
    }
  }

  Future<void> disconnect() async {
    try {
      await _method.invokeMethod<bool>('disconnect');
    } catch (_) {
      // Non-fatal if already disconnected.
    }
  }

  Future<String?> getConnectedAddress() async {
    try {
      return await _method.invokeMethod<String>('getConnectedAddress');
    } catch (_) {
      return null;
    }
  }

  Stream<BleSensorDevice> get scanResults {
    _scanStream ??= _scanEvents
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) {
          final map = event as Map<dynamic, dynamic>;
          return BleSensorDevice(
            address: map['address'] as String,
            name: map['name'] as String?,
            rssi: (map['rssi'] as num?)?.toInt() ?? 0,
          );
        });
    return _scanStream!;
  }

  /// Both HR readings and connection-state changes arrive on the same native
  /// event channel; this filters to just the readings.
  Stream<HeartRateReading> get heartRateStream {
    _readingStream ??= _readingEvents
        .receiveBroadcastStream()
        .where((event) => event is Map && event.containsKey('heartRateBpm'))
        .map((event) {
          final map = event as Map<dynamic, dynamic>;
          return HeartRateReading(
            bpm: (map['heartRateBpm'] as num).toInt(),
            timestampMs: (map['timestampMs'] as num).toInt(),
          );
        });
    return _readingStream!;
  }

  Stream<bool> get connectionState {
    _connectionStream ??= _readingEvents
        .receiveBroadcastStream()
        .where((event) => event is Map && event.containsKey('connected'))
        .map((event) => (event as Map)['connected'] as bool);
    return _connectionStream!;
  }
}
