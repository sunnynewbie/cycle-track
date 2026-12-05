import 'dart:math' as math;

const double _gravityMps2 = 9.80665;
const double _rollingResistanceCoeff = 0.005;
const double _airDensityKgM3 = 1.225;
const double _dragAreaCoeffM2 = 0.4; // CdA for an upright commuter posture.
const double _bikeMassKg = 10.0;
const double _mechanicalEfficiency = 0.24; // Human metabolic -> mechanical conversion.
const double _joulesPerKcal = 4184.0;

/// Estimates instantaneous cycling power output in watts from speed and
/// grade, using the standard simplified model (rolling resistance +
/// aerodynamic drag + climbing, acceleration ignored) that cycling computers
/// use without a dedicated power-meter sensor.
///
/// [gradePercent] is signed (positive uphill, negative downhill). Power is
/// clamped to zero: coasting downhill is ~no effort, never negative effort.
double estimatedPowerWatts({
  required double speedMps,
  required double gradePercent,
  required double riderMassKg,
}) {
  if (speedMps <= 0) return 0.0;
  final totalMassKg = riderMassKg + _bikeMassKg;
  final grade = gradePercent / 100.0;

  final rollingWatts = _rollingResistanceCoeff * totalMassKg * _gravityMps2 * speedMps;
  final aeroWatts = 0.5 * _airDensityKgM3 * _dragAreaCoeffM2 * math.pow(speedMps, 3);
  final climbWatts = totalMassKg * _gravityMps2 * grade * speedMps;

  final total = rollingWatts + aeroWatts + climbWatts;
  return total < 0 ? 0.0 : total;
}

/// Converts a mechanical power output sustained for [seconds] into an
/// estimated metabolic energy cost in kilocalories.
double caloriesFromWatts(double watts, double seconds) {
  if (watts <= 0 || seconds <= 0) return 0.0;
  final joules = watts * seconds;
  return joules / _mechanicalEfficiency / _joulesPerKcal;
}

enum EffortZone { low, moderate, high }

/// Classifies [powerWatts] relative to [rideAvgPowerWatts] — self-normalizing
/// per rider/fitness level, unlike fixed absolute speed bands.
EffortZone classifyEffort(double powerWatts, double rideAvgPowerWatts) {
  if (rideAvgPowerWatts <= 0) return EffortZone.low;
  final ratio = powerWatts / rideAvgPowerWatts;
  if (ratio < 0.7) return EffortZone.low;
  if (ratio > 1.3) return EffortZone.high;
  return EffortZone.moderate;
}

/// Classifies [heartRateBpm] relative to [rideAvgHeartRateBpm] — same
/// self-normalizing ratio approach as [classifyEffort], but driven by a
/// paired BLE sensor's measured heart rate instead of an estimated power
/// output. Preferred over [classifyEffort] whenever a sensor is connected,
/// since it reflects the rider's actual physiological effort rather than a
/// generic physics model.
EffortZone classifyEffortFromHeartRate(int heartRateBpm, double rideAvgHeartRateBpm) {
  if (rideAvgHeartRateBpm <= 0) return EffortZone.low;
  final ratio = heartRateBpm / rideAvgHeartRateBpm;
  if (ratio < 0.85) return EffortZone.low;
  if (ratio > 1.15) return EffortZone.high;
  return EffortZone.moderate;
}
