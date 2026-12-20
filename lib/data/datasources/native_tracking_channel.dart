import 'package:flutter/services.dart';

import '../../domain/entities/ride.dart';

/// Native platform channel bridge to Android's LocationManager foreground service.
class NativeTrackingChannel {
  static const MethodChannel _method = MethodChannel('com.example.cycle_track/tracking');
  static const EventChannel _events = EventChannel('com.example.cycle_track/location_stream');

  Stream<TrackPoint>? _locationStream;

  Future<bool> checkPermissions() async {
    try {
      return await _method.invokeMethod<bool>('checkPermissions') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> requestPermissions() async {
    try {
      return await _method.invokeMethod<bool>('requestPermissions') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> checkNotificationPermission() async {
    try {
      return await _method.invokeMethod<bool>('checkNotificationPermission') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> requestNotificationPermission() async {
    try {
      return await _method.invokeMethod<bool>('requestNotificationPermission') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> isGpsEnabled() async {
    try {
      return await _method.invokeMethod<bool>('isGpsEnabled') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> openLocationSettings() async {
    try {
      await _method.invokeMethod<bool>('openLocationSettings');
    } catch (_) {
      // Fallback: ignore if platform settings cannot be opened.
    }
  }

  Future<void> openAppSettings() async {
    try {
      await _method.invokeMethod<bool>('openAppSettings');
    } catch (_) {
      // Fallback: ignore if platform settings cannot be opened.
    }
  }

  Future<void> startTracking() async {
    await _method.invokeMethod<bool>('startTracking');
  }

  Future<void> pauseTracking() async {
    try {
      await _method.invokeMethod<bool>('pauseTracking');
    } catch (_) {
      // Non-fatal if service already stopped.
    }
  }

  /// Stops the clock but keeps GPS running, so movement can resume the ride.
  Future<void> autoPauseTracking() async {
    try {
      await _method.invokeMethod<bool>('autoPauseTracking');
    } catch (_) {
      // Non-fatal if service already stopped.
    }
  }

  Future<void> resumeTracking() async {
    try {
      await _method.invokeMethod<bool>('resumeTracking');
    } catch (_) {
      // Non-fatal if service already stopped.
    }
  }

  Future<void> stopTracking() async {
    try {
      await _method.invokeMethod<bool>('stopTracking');
    } catch (_) {
      // Non-fatal if service already stopped.
    }
  }

  Future<void> updateNotification(String summary, {String? chip}) async {
    try {
      await _method.invokeMethod<bool>('updateNotification', {
        'summary': summary,
        'chip': chip,
      });
    } catch (_) {
      // Live notification updates are best-effort and must never interrupt tracking.
    }
  }

  /// Says [text] aloud. False if the phone has no working speech engine.
  Future<bool> speak(String text) async {
    try {
      final spoken = await _method
          .invokeMethod<bool>('speak', {'text': text})
          .timeout(const Duration(seconds: 10));
      return spoken ?? false;
    } catch (_) {
      // Announcements are best-effort and must never interrupt tracking.
      return false;
    }
  }

  /// 'allowed', 'blocked' or 'unsupported' (before Android 16).
  Future<String> liveUpdatesStatus() async {
    try {
      return await _method.invokeMethod<String>('liveUpdatesStatus') ?? 'unsupported';
    } catch (_) {
      return 'unsupported';
    }
  }

  Future<void> openLiveUpdatesSettings() async {
    try {
      await _method.invokeMethod<bool>('openLiveUpdatesSettings');
    } catch (_) {
      // Fallback: ignore if platform settings cannot be opened.
    }
  }

  Future<void> shareGpx(
    String fileName,
    String content, {
    String mimeType = 'application/gpx+xml',
  }) async {
    await _method.invokeMethod<bool>('shareGpx', {
      'fileName': fileName,
      'content': content,
      'mimeType': mimeType,
    });
  }

  Future<void> shareImage(String fileName, Uint8List bytes) async {
    await _method.invokeMethod<bool>('shareImage', {
      'fileName': fileName,
      'bytes': bytes,
    });
  }

  Future<void> saveImage(String fileName, Uint8List bytes) async {
    await _method.invokeMethod<bool>('saveImage', {
      'fileName': fileName,
      'bytes': bytes,
    });
  }

  Stream<TrackPoint> get locationStream {
    _locationStream ??= _events
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) {
          final map = event as Map<dynamic, dynamic>;
          return TrackPoint(
            lat: (map['lat'] as num).toDouble(),
            lon: (map['lon'] as num).toDouble(),
            altitude: (map['altitude'] as num?)?.toDouble() ?? 0.0,
            speedMps: (map['speedMps'] as num?)?.toDouble() ?? 0.0,
            accuracy: (map['accuracy'] as num?)?.toDouble() ?? 999.0,
            timestampMs: (map['timestampMs'] as num).toInt(),
            verticalAccuracy: (map['verticalAccuracy'] as num?)?.toDouble(),
            speedAccuracy: (map['speedAccuracy'] as num?)?.toDouble(),
            hasSpeed: (map['hasSpeed'] as bool?) ?? true,
          );
        });
    return _locationStream!;
  }
}
