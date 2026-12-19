// The effort chart: pauses are left out, smoothing averages into buckets,
// and touching the chart reads out a moment of the ride.
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:cycle_track/core/utils/effort_math.dart';
import 'package:cycle_track/domain/entities/ride.dart';
import 'package:cycle_track/presentation/widgets/effort_timeline.dart';
import 'package:flutter_test/flutter_test.dart';

const _metersPerDegreeLat = 111195.0;

/// A straight ride north: one fix per [stepSec] at [speedsMps] in turn.
List<TrackPoint> _ride(
  List<double> speedsMps, {
  int stepSec = 5,
  int startMs = 0,
}) {
  final points = <TrackPoint>[];
  var north = 0.0;
  var t = startMs;
  points.add(
    TrackPoint(
      lat: 0,
      lon: 0,
      altitude: 0,
      speedMps: 0,
      accuracy: 4,
      timestampMs: t,
    ),
  );
  for (final v in speedsMps) {
    north += v * stepSec;
    t += stepSec * 1000;
    points.add(
      TrackPoint(
        lat: north / _metersPerDegreeLat,
        lon: 0,
        altitude: 0,
        speedMps: v,
        accuracy: 4,
        timestampMs: t,
      ),
    );
  }
  return points;
}

void main() {
  group('effortSegments', () {
    test('ratios are relative to typical effort; start times add up', () {
      final segments = effortSegments(_ride([4, 4, 8, 8, 4, 4]), 75);
      expect(segments, hasLength(6));
      // Most of the ride is at 4 m/s, so that is "typical" (100%).
      expect(segments[0].ratio, closeTo(1.0, 1e-9));
      expect(segments[0].zone, EffortZone.moderate);
      expect(segments[2].zone, EffortZone.high);
      expect(segments[3].startMs, 15000);
    });

    test('one GPS jump does not turn the rest of the ride into low effort', () {
      // Steady 5 m/s riding, then a 600 m jump in 18 s (a bad fix).
      final steady = _ride(List.filled(20, 5.0));
      final last = steady.last;
      final glitch = TrackPoint(
        lat: last.lat + 600 / _metersPerDegreeLat,
        lon: 0,
        altitude: 0,
        speedMps: 0,
        accuracy: 4,
        timestampMs: last.timestampMs + 18000,
      );
      final segments = effortSegments([...steady, glitch], 75);
      final steadyZones = segments.take(20).map((s) => s.zone).toSet();
      expect(steadyZones, {EffortZone.moderate});
      expect(segments.last.zone, EffortZone.high);
    });

    test('a pause between fixes is left out, not counted as low effort', () {
      final before = _ride([5, 5, 5]);
      // Next fix 10 minutes later, from the same spot onwards.
      final last = before.last;
      final after = [
        TrackPoint(
          lat: last.lat + 25 / _metersPerDegreeLat,
          lon: 0,
          altitude: 0,
          speedMps: 5,
          accuracy: 4,
          timestampMs: last.timestampMs + 10 * 60 * 1000,
        ),
        TrackPoint(
          lat: last.lat + 50 / _metersPerDegreeLat,
          lon: 0,
          altitude: 0,
          speedMps: 5,
          accuracy: 4,
          timestampMs: last.timestampMs + 10 * 60 * 1000 + 5000,
        ),
      ];
      final segments = effortSegments([...before, ...after], 75);
      final total = segments.fold<double>(0, (sum, s) => sum + s.durationMs);
      expect(total, 20000); // 3 + 1 ridden stretches of 5s; the pause is gone.
    });
  });

  group('smoothEffort', () {
    test('averages into buckets of at least 10s', () {
      final segments = effortSegments(_ride(List.filled(12, 5.0)), 75);
      final samples = smoothEffort(segments);
      expect(samples, hasLength(6)); // 60s of riding / 10s buckets
      for (final s in samples) {
        expect(s.ratio, closeTo(1.0, 1e-9));
        expect(s.zone, EffortZone.moderate);
      }
    });

    test('never makes more buckets than asked for on a long ride', () {
      final segments = effortSegments(_ride(List.filled(2000, 5.0)), 75);
      expect(
        smoothEffort(segments, maxBuckets: 120).length,
        lessThanOrEqualTo(120),
      );
    });

    test('returns nothing for no segments', () {
      expect(smoothEffort(const []), isEmpty);
    });
  });

  testWidgets(
    'touching the chart reads out that moment, letting go clears it',
    (tester) async {
      final points = _ride([...List.filled(12, 4.0), ...List.filled(12, 9.0)]);
      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: Center(
              child: SizedBox(
                width: 360,
                child: EffortTimeline(points: points, riderWeightKg: 75),
              ),
            ),
          ),
        ),
      );
      expect(find.text('% of your typical effort'), findsOneWidget);

      final chart = find.byType(CustomPaint).last;
      final gesture = await tester.startGesture(tester.getCenter(chart));
      await gesture.moveBy(const Offset(120, 0));
      await tester.pump();
      expect(find.text('% of your typical effort'), findsNothing);
      expect(find.textContaining('· High'), findsOneWidget);

      await gesture.up();
      await tester.pump();
      expect(find.text('% of your typical effort'), findsOneWidget);
    },
  );
}
