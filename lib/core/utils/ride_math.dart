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

const _earthRadiusM = 6371000.0;

/// A single axis of a constant-velocity Kalman filter: state `[position,
/// velocity]`, propagated with the discretized continuous-white-noise-
/// acceleration process model.
class _AxisKalman {
  _AxisKalman(this._processNoiseAccelStdMps2);

  final double _processNoiseAccelStdMps2;
  double _pos = 0.0;
  double _vel = 0.0;
  // Covariance matrix [[pPos, pCross], [pCross, pVel]].
  double _pPos = 0.0;
  double _pCross = 0.0;
  double _pVel = 0.0;

  void init(double measurementVariance) {
    _pos = 0.0;
    _vel = 0.0;
    _pPos = measurementVariance;
    _pCross = 0.0;
    // Initial velocity is unknown; a large variance lets the first real
    // correction be trusted almost entirely.
    _pVel = 100.0;
  }

  /// Predicts forward by [dt] seconds, then corrects against [measurement]
  /// (also in meters, same axis) with the given [measurementVariance].
  /// Returns the corrected position.
  double step(double dt, double measurement, double measurementVariance) {
    if (dt > 0) {
      // Predict: pos += vel * dt; propagate covariance with F = [[1, dt], [0, 1]].
      _pos += _vel * dt;
      final newPPos = _pPos + 2 * dt * _pCross + dt * dt * _pVel;
      final newPCross = _pCross + dt * _pVel;
      _pPos = newPPos;
      _pCross = newPCross;

      final sigmaA2 = _processNoiseAccelStdMps2 * _processNoiseAccelStdMps2;
      _pPos += sigmaA2 * (dt * dt * dt * dt) / 4.0;
      _pCross += sigmaA2 * (dt * dt * dt) / 2.0;
      _pVel += sigmaA2 * dt * dt;
    }

    // Update against the new measurement (observes position only).
    final s = _pPos + measurementVariance;
    final kPos = s > 0 ? _pPos / s : 0.0;
    final kVel = s > 0 ? _pCross / s : 0.0;
    final innovation = measurement - _pos;

    _pos += kPos * innovation;
    _vel += kVel * innovation;
    final pPosNext = (1 - kPos) * _pPos;
    final pCrossNext = (1 - kPos) * _pCross;
    final pVelNext = _pVel - kVel * _pCross;
    _pPos = pPosNext;
    _pCross = pCrossNext;
    _pVel = pVelNext;

    return _pos;
  }
}

/// Constant-velocity Kalman filter smoothing noisy GPS fixes in a local
/// east/north tangent plane (two independent [_AxisKalman] axes — valid
/// since GPS position noise is assumed isotropic).
///
/// Tracking velocity alongside position (unlike a plain moving average)
/// means the filter predicts forward between fixes instead of just lagging,
/// so it damps jitter without the systematic lag a naive exponential
/// smoother has. This feeds the stored/rendered route trace and GPX export
/// only — see `RideBloc`, which keeps distance/speed/elevation math on the
/// raw fix against its own outlier/teleport/stationary-drift gating.
class GpsKalmanFilter {
  GpsKalmanFilter({double accelStdMps2 = 2.0})
      : _east = _AxisKalman(accelStdMps2),
        _north = _AxisKalman(accelStdMps2);

  final _AxisKalman _east;
  final _AxisKalman _north;
  double? _originLat;
  double? _originLon;
  int? _lastTimestampMs;

  ({double lat, double lon}) smooth(
    double lat,
    double lon,
    double accuracyMeters,
    int timestampMs,
  ) {
    final variance = accuracyMeters * accuracyMeters;
    final originLat = _originLat;
    final originLon = _originLon;

    if (originLat == null || originLon == null) {
      _originLat = lat;
      _originLon = lon;
      _lastTimestampMs = timestampMs;
      _east.init(variance);
      _north.init(variance);
      return (lat: lat, lon: lon);
    }

    final dt = ((timestampMs - (_lastTimestampMs ?? timestampMs)) / 1000.0)
        .clamp(0.0, 30.0);
    _lastTimestampMs = timestampMs;

    final dx = _degToRad(lon - originLon) * math.cos(_degToRad(originLat)) * _earthRadiusM;
    final dy = _degToRad(lat - originLat) * _earthRadiusM;

    final filteredX = _east.step(dt, dx, variance);
    final filteredY = _north.step(dt, dy, variance);

    final filteredLat = originLat + (filteredY / _earthRadiusM) * (180.0 / math.pi);
    final filteredLon = originLon +
        (filteredX / (_earthRadiusM * math.cos(_degToRad(originLat)))) * (180.0 / math.pi);
    return (lat: filteredLat, lon: filteredLon);
  }

  void reset() {
    _originLat = null;
    _originLon = null;
    _lastTimestampMs = null;
  }
}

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
