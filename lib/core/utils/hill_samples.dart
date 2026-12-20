import 'dart:math' as math;

import '../../domain/entities/ride.dart';
import 'ride_math.dart';

/// One short stretch of a ride: how high, how fast, when and where.
class HillSample {
  const HillSample({
    required this.distanceM,
    required this.altitudeM,
    required this.speedMps,
    required this.elapsedMs,
    required this.point,
  });

  /// Distance from the start to the middle of the stretch.
  final double distanceM;
  final double altitudeM;
  final double speedMps;

  /// Riding time from the start to the middle of the stretch, pauses left out.
  final double elapsedMs;

  /// A GPS fix inside the stretch, for marking it on the map.
  final TrackPoint point;
}

/// A longer gap between two fixes is a pause, as in the effort chart.
const _maxGapMs = 60 * 1000;

/// Averages a ride into at most [maxSamples] stretches of equal distance.
///
/// Distances are scaled so the last one ends at [totalDistanceM], the ride's
/// recorded distance: adding up raw GPS positions gives a slightly different
/// total, and the chart must agree with the number shown above it.
List<HillSample> hillSamples(
  List<TrackPoint> points, {
  required double totalDistanceM,
  int maxSamples = 120,
}) {
  if (points.length < 2 || totalDistanceM <= 0) return const [];

  // Distance and riding time at each fix.
  final meters = List<double>.filled(points.length, 0);
  final times = List<double>.filled(points.length, 0);
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1];
    final b = points[i];
    final dt = b.timestampMs - a.timestampMs;
    final isRiding = dt > 0 && dt <= _maxGapMs;
    meters[i] =
        meters[i - 1] + (isRiding ? haversineMeters(a.lat, a.lon, b.lat, b.lon) : 0);
    times[i] = times[i - 1] + (isRiding ? dt : 0);
  }
  if (meters.last <= 0) return const [];

  final scale = totalDistanceM / meters.last;
  final count = math.min(maxSamples, points.length - 1);
  final length = meters.last / count;

  final samples = <HillSample>[];
  var first = 0;
  for (var bucket = 0; bucket < count; bucket++) {
    final end = bucket == count - 1 ? double.infinity : (bucket + 1) * length;
    var last = first;
    var altitude = 0.0;
    while (last < points.length && meters[last] < end) {
      altitude += points[last].altitude;
      last++;
    }
    final fixes = last - first;
    if (fixes == 0) continue; // Fixes further apart than one stretch.

    // Measure from the fix before, so a stretch with one fix has a speed too.
    final from = math.max(0, first - 1);
    final to = math.max(from + 1, last - 1);
    final seconds = (times[to] - times[from]) / 1000;
    samples.add(
      HillSample(
        distanceM: (meters[first] + meters[last - 1]) / 2 * scale,
        altitudeM: altitude / fixes,
        speedMps: seconds > 0 ? (meters[to] - meters[from]) * scale / seconds : 0,
        elapsedMs: (times[first] + times[last - 1]) / 2,
        point: points[(first + last - 1) ~/ 2],
      ),
    );
    first = last;
  }
  return samples;
}
