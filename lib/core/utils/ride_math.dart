import 'dart:math' as math;

/// Pure-Dart Haversine distance in meters between two WGS84 coordinates.
double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
  const earthRadiusM = 6371000.0;
  final dLat = _degToRad(lat2 - lat1);
  final dLon = _degToRad(lon2 - lon1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_degToRad(lat1)) *
          math.cos(_degToRad(lat2)) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return earthRadiusM * c;
}

double _degToRad(double deg) => deg * (math.pi / 180.0);

/// Unit formatting helpers for Metric and Imperial display.
class RideUnits {
  static String speedValue(double mps, {required bool isMetric}) {
    final val = isMetric ? mps * 3.6 : mps * 2.23693629;
    return val.toStringAsFixed(1);
  }

  static String speedUnit({required bool isMetric}) => isMetric ? 'km/h' : 'mph';

  static String distanceValue(double meters, {required bool isMetric}) {
    final val = isMetric ? meters / 1000.0 : meters / 1609.344;
    return val.toStringAsFixed(2);
  }

  static String distanceUnit({required bool isMetric}) => isMetric ? 'km' : 'mi';

  static String elevationValue(double meters, {required bool isMetric}) {
    final val = isMetric ? meters : meters * 3.28084;
    return val.round().toString();
  }

  static String elevationUnit({required bool isMetric}) => isMetric ? 'm' : 'ft';

  static String formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }
}
