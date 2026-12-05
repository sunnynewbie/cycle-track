/// Running/walking speed thresholds, in m/s, used to filter GPS drift and
/// teleport spikes — much wider at the bottom than cycling's (a very slow
/// walk is still real movement) and far narrower at the top (nobody walks or
/// runs anywhere near cycling speeds).
const double runWalkMinSpeedMps = 0.3; // ~1.1 km/h; a slow stroll.
const double runWalkMaxSpeedMps = 9.0; // ~32.4 km/h; a fast elite sprint, generously capped.

/// Speed (m/s) → MET (metabolic equivalent) breakpoints, from the Compendium
/// of Physical Activities. Walking and running sit on different metabolic
/// curves (a fast walk costs far less than a slow jog at a similar speed),
/// so the breakpoints are dense around the ~2.2 m/s (~8 km/h) walk→jog
/// transition, making that stretch rise much more steeply than the
/// surrounding walking/running bands it's linearly interpolated between.
const List<(double speedMps, double met)> _metBreakpoints = [
  (0.0, 1.3), // standing/essentially stationary.
  (0.5, 2.0), // very slow stroll.
  (0.9, 2.8), // ~3.2 km/h walk.
  (1.3, 3.5), // ~4.7 km/h walk.
  (1.8, 4.5), // ~6.5 km/h brisk walk.
  (2.2, 8.3), // transition into jogging (~8 km/h).
  (2.68, 9.8), // ~9.6 km/h jog.
  (3.13, 11.0), // ~11.3 km/h run.
  (3.58, 11.8), // ~12.9 km/h run.
  (4.02, 12.8), // ~14.5 km/h run.
  (4.47, 14.5), // ~16.1 km/h fast run.
  (5.36, 16.0), // ~19.3 km/h, capped for sprinting beyond this.
];

/// Interpolates a MET value for [speedMps] from [_metBreakpoints].
double metFromSpeed(double speedMps) {
  if (speedMps <= _metBreakpoints.first.$1) return _metBreakpoints.first.$2;
  if (speedMps >= _metBreakpoints.last.$1) return _metBreakpoints.last.$2;
  for (var i = 1; i < _metBreakpoints.length; i++) {
    final (hiSpeed, hiMet) = _metBreakpoints[i];
    if (speedMps > hiSpeed) continue;
    final (loSpeed, loMet) = _metBreakpoints[i - 1];
    final t = (speedMps - loSpeed) / (hiSpeed - loSpeed);
    return loMet + (hiMet - loMet) * t;
  }
  return _metBreakpoints.last.$2;
}

/// Standard MET calorie formula: kcal/min = MET × 3.5 × weightKg / 200.
double caloriesFromMet(double met, double weightKg, double seconds) {
  if (met <= 0 || seconds <= 0) return 0.0;
  final kcalPerMinute = met * 3.5 * weightKg / 200.0;
  return kcalPerMinute * (seconds / 60.0);
}
