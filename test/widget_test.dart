import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:cycle_track/core/utils/effort_math.dart';
import 'package:cycle_track/core/utils/gpx_exporter.dart';
import 'package:cycle_track/core/utils/ride_math.dart';
import 'package:cycle_track/core/utils/ride_stats.dart';
import 'package:cycle_track/core/utils/run_math.dart';
import 'package:cycle_track/core/utils/tcx_exporter.dart';
import 'package:cycle_track/domain/entities/activity_type.dart';
import 'package:cycle_track/domain/entities/ride.dart';
import 'package:cycle_track/main.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_bloc.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_event.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_state.dart';
import 'package:cycle_track/presentation/widgets/effort_timeline.dart';
import 'package:cycle_track/presentation/widgets/history_stats_card.dart';
import 'package:cycle_track/presentation/widgets/route_canvas.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_ride_repository.dart';

void main() {
  group('haversineMeters', () {
    test('returns 0 for identical coordinates', () {
      expect(haversineMeters(37.7749, -122.4194, 37.7749, -122.4194), 0.0);
    });

    test('computes ~111.19 km per degree of latitude', () {
      final meters = haversineMeters(0.0, 0.0, 1.0, 0.0);
      expect(meters, closeTo(111195.0, 50.0));
    });
  });

  group('GpsKalmanFilter', () {
    test('smooths a noisy straight-line path to within a few meters', () {
      final filter = GpsKalmanFilter();
      const speedMps = 5.0;
      const earthRadiusM = 6371000.0;

      double latForNorthOffset(double northMeters) =>
          (northMeters / earthRadiusM) * (180.0 / 3.141592653589793);

      var maxErrorM = 0.0;
      for (var i = 1; i <= 20; i++) {
        final trueNorthM = speedMps * i;
        // Alternate a small jitter around the true straight-line position.
        final noisyNorthM = trueNorthM + (i.isEven ? 1.5 : -1.5);
        final lat = latForNorthOffset(noisyNorthM);
        final result = filter.smooth(lat, 0.0, 5.0, i * 1000);

        final filteredNorthM = haversineMeters(0.0, 0.0, result.lat, 0.0);
        final errorM = (filteredNorthM - trueNorthM).abs();
        if (i >= 5) {
          // Early samples are expected to still be converging.
          maxErrorM = maxErrorM < errorM ? errorM : maxErrorM;
        }
      }
      expect(maxErrorM, lessThan(5.0));
    });

    test('repeated identical fixes converge instead of drifting', () {
      final filter = GpsKalmanFilter();
      const lat = 10.0;
      const lon = 20.0;

      ({double lat, double lon})? last;
      for (var i = 0; i < 6; i++) {
        last = filter.smooth(lat, lon, 5.0, i * 1000);
      }

      expect(haversineMeters(lat, lon, last!.lat, last.lon), lessThan(1.0));
    });
  });

  group('effort_math', () {
    test('a steep slow climb estimates higher power than a flat fast ride '
        'at the same speed', () {
      const speedMps = 4.0;
      final flatWatts = estimatedPowerWatts(
        speedMps: speedMps,
        gradePercent: 0.0,
        riderMassKg: 75.0,
      );
      final climbWatts = estimatedPowerWatts(
        speedMps: speedMps,
        gradePercent: 8.0,
        riderMassKg: 75.0,
      );
      expect(climbWatts, greaterThan(flatWatts));
    });

    test('coasting downhill never yields negative power', () {
      final watts = estimatedPowerWatts(
        speedMps: 10.0,
        gradePercent: -15.0,
        riderMassKg: 75.0,
      );
      expect(watts, 0.0);
    });

    test('caloriesFromWatts lands in a plausible range for a real effort', () {
      // ~150W sustained for 1 hour is a light-moderate ride; expect roughly
      // 100-200 kcal per 15 minutes of that, i.e. a few hundred for an hour.
      final kcal = caloriesFromWatts(150.0, 3600.0);
      expect(kcal, inInclusiveRange(400.0, 700.0));
    });

    test('caloriesFromWatts is zero for no power or no time', () {
      expect(caloriesFromWatts(0.0, 100.0), 0.0);
      expect(caloriesFromWatts(150.0, 0.0), 0.0);
    });

    test('classifyEffort respects the 0.7x/1.3x relative thresholds', () {
      expect(classifyEffort(50.0, 100.0), EffortZone.low);
      expect(classifyEffort(69.0, 100.0), EffortZone.low);
      expect(classifyEffort(70.0, 100.0), EffortZone.moderate);
      expect(classifyEffort(100.0, 100.0), EffortZone.moderate);
      expect(classifyEffort(130.0, 100.0), EffortZone.moderate);
      expect(classifyEffort(131.0, 100.0), EffortZone.high);
    });

    test('classifyEffort treats a zero ride average as low effort', () {
      expect(classifyEffort(0.0, 0.0), EffortZone.low);
    });
  });

  group('computeRideStats', () {
    Ride rideOn(DateTime day, {double distanceMeters = 5000.0, int durationMs = 1200000}) {
      return Ride(
        startedAtMs: day.millisecondsSinceEpoch,
        endedAtMs: day.millisecondsSinceEpoch + durationMs,
        durationMs: durationMs,
        distanceMeters: distanceMeters,
        avgSpeedMps: 0.0,
        maxSpeedMps: 0.0,
        elevationGainMeters: 0.0,
      );
    }

    test('sums distance and duration only for rides within the current week', () {
      // A Wednesday, so the week start (Monday) is 2 days earlier.
      final now = DateTime(2024, 1, 10);
      final rides = [
        rideOn(DateTime(2024, 1, 8), distanceMeters: 1000.0), // Monday, in week.
        rideOn(DateTime(2024, 1, 10), distanceMeters: 2000.0), // today, in week.
        rideOn(DateTime(2024, 1, 7), distanceMeters: 9000.0), // last Sunday, out.
      ];

      final stats = computeRideStats(rides, now: now);
      expect(stats.weekDistanceMeters, 3000.0);
      expect(stats.weekDuration, const Duration(milliseconds: 2400000));
    });

    test('sums distance and duration only for rides within the current month', () {
      final now = DateTime(2024, 3, 15);
      final rides = [
        rideOn(DateTime(2024, 3, 1), distanceMeters: 4000.0),
        rideOn(DateTime(2024, 3, 15), distanceMeters: 6000.0),
        rideOn(DateTime(2024, 2, 28), distanceMeters: 9999.0),
      ];

      final stats = computeRideStats(rides, now: now);
      expect(stats.monthDistanceMeters, 10000.0);
    });

    test('current streak counts consecutive days ending today', () {
      final now = DateTime(2024, 1, 10);
      final rides = [
        rideOn(DateTime(2024, 1, 10)),
        rideOn(DateTime(2024, 1, 9)),
        rideOn(DateTime(2024, 1, 8)),
        rideOn(DateTime(2024, 1, 5)), // gap before this.
      ];

      expect(computeRideStats(rides, now: now).currentStreakDays, 3);
    });

    test('current streak stays alive if yesterday was ridden but today not yet', () {
      final now = DateTime(2024, 1, 10);
      final rides = [rideOn(DateTime(2024, 1, 9)), rideOn(DateTime(2024, 1, 8))];

      expect(computeRideStats(rides, now: now).currentStreakDays, 2);
    });

    test('current streak is zero after a two-day gap', () {
      final now = DateTime(2024, 1, 10);
      final rides = [rideOn(DateTime(2024, 1, 7))];

      expect(computeRideStats(rides, now: now).currentStreakDays, 0);
    });

    test('longest streak finds the best run even if it is not the current one', () {
      final now = DateTime(2024, 1, 20);
      final rides = [
        rideOn(DateTime(2024, 1, 1)),
        rideOn(DateTime(2024, 1, 2)),
        rideOn(DateTime(2024, 1, 3)),
        rideOn(DateTime(2024, 1, 4)),
        rideOn(DateTime(2024, 1, 10)),
      ];

      final stats = computeRideStats(rides, now: now);
      expect(stats.longestStreakDays, 4);
      expect(stats.currentStreakDays, 0);
    });

    test('returns all zeros for an empty ride list', () {
      final stats = computeRideStats(const [], now: DateTime(2024, 1, 10));
      expect(stats.weekDistanceMeters, 0.0);
      expect(stats.monthDistanceMeters, 0.0);
      expect(stats.currentStreakDays, 0);
      expect(stats.longestStreakDays, 0);
    });

    test('multiple rides on the same day only count once toward the streak', () {
      final now = DateTime(2024, 1, 10);
      final rides = [
        rideOn(DateTime(2024, 1, 10, 7)),
        rideOn(DateTime(2024, 1, 10, 18)),
      ];

      expect(computeRideStats(rides, now: now).currentStreakDays, 1);
    });
  });

  testWidgets('HistoryStatsCard renders week/month totals and streak', (tester) async {
    final now = DateTime.now();
    final rides = [
      Ride(
        startedAtMs: now.millisecondsSinceEpoch,
        endedAtMs: now.millisecondsSinceEpoch + 1200000,
        durationMs: 1200000,
        distanceMeters: 8000.0,
        avgSpeedMps: 6.0,
        maxSpeedMps: 9.0,
        elevationGainMeters: 50.0,
      ),
    ];

    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: Center(child: HistoryStatsCard(rides: rides, isMetric: true)),
        ),
      ),
    );

    expect(find.text('This Week'), findsOneWidget);
    expect(find.text('This Month'), findsOneWidget);
    expect(find.textContaining('Streak: 1 day'), findsOneWidget);
    expect(find.textContaining('Best: 1 day'), findsOneWidget);
  });

  group('RideUnits', () {
    test('formats metric and imperial values', () {
      expect(RideUnits.speedValue(10.0, isMetric: true), '36.0');
      expect(RideUnits.speedValue(10.0, isMetric: false), '22.4');
      expect(RideUnits.distanceValue(5000.0, isMetric: true), '5.00');
      expect(RideUnits.distanceValue(1609.344, isMetric: false), '1.00');
      expect(RideUnits.elevationValue(100.0, isMetric: true), '100');
      expect(RideUnits.elevationValue(100.0, isMetric: false), '328');
      expect(RideUnits.formatDuration(const Duration(minutes: 5, seconds: 7)), '05:07');
      expect(
        RideUnits.formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)),
        '1:02:03',
      );
    });
  });

  group('buildGpxXml', () {
    test('produces valid GPX 1.1 trackpoints', () {
      const ride = Ride(
        id: 1,
        startedAtMs: 1700000000000,
        endedAtMs: 1700000060000,
        durationMs: 60000,
        distanceMeters: 500,
        avgSpeedMps: 8.3,
        maxSpeedMps: 10.0,
        elevationGainMeters: 12.0,
      );
      const points = [
        TrackPoint(
          lat: 37.7749,
          lon: -122.4194,
          altitude: 15.2,
          speedMps: 5.0,
          accuracy: 4.0,
          timestampMs: 1700000000000,
        ),
      ];
      final xml = buildGpxXml(ride, points);
      expect(xml, contains('<gpx version="1.1"'));
      expect(xml, contains('<trkpt lat="37.774900" lon="-122.419400">'));
      expect(xml, contains('<ele>15.2</ele>'));
    });
  });

  group('run_math', () {
    test('metFromSpeed increases monotonically with speed', () {
      final speeds = [0.0, 0.9, 1.8, 2.2, 3.13, 4.47, 6.0];
      var lastMet = 0.0;
      for (final s in speeds) {
        final met = metFromSpeed(s);
        expect(met, greaterThanOrEqualTo(lastMet));
        lastMet = met;
      }
    });

    test('MET rises much faster per m/s across the walk-to-jog transition than within walking', () {
      final walkingDeltaPerMs = (metFromSpeed(1.3) - metFromSpeed(0.9)) / (1.3 - 0.9);
      final transitionDeltaPerMs = (metFromSpeed(2.2) - metFromSpeed(1.8)) / (2.2 - 1.8);
      expect(transitionDeltaPerMs, greaterThan(walkingDeltaPerMs * 2));
    });

    test('caloriesFromMet is zero for no time or no MET', () {
      expect(caloriesFromMet(0.0, 70.0, 600.0), 0.0);
      expect(caloriesFromMet(8.0, 70.0, 0.0), 0.0);
    });

    test('caloriesFromMet scales with weight and duration', () {
      final lighter = caloriesFromMet(8.0, 60.0, 600.0);
      final heavier = caloriesFromMet(8.0, 90.0, 600.0);
      expect(heavier, greaterThan(lighter));
    });
  });

  group('buildTcxXml', () {
    test('produces a valid TCX lap with cumulative point distance', () {
      const ride = Ride(
        id: 1,
        startedAtMs: 1700000000000,
        endedAtMs: 1700000060000,
        durationMs: 60000,
        distanceMeters: 500,
        avgSpeedMps: 8.3,
        maxSpeedMps: 10.0,
        elevationGainMeters: 12.0,
        caloriesKcal: 42.0,
      );
      const points = [
        TrackPoint(
          lat: 0.0,
          lon: 0.0,
          altitude: 10.0,
          speedMps: 5.0,
          accuracy: 4.0,
          timestampMs: 1700000000000,
        ),
        TrackPoint(
          lat: 0.001,
          lon: 0.0,
          altitude: 12.0,
          speedMps: 5.0,
          accuracy: 4.0,
          timestampMs: 1700000020000,
        ),
      ];
      final xml = buildTcxXml(ride, points);
      expect(xml, contains('<TrainingCenterDatabase'));
      expect(xml, contains('<Activity Sport="Biking">'));
      expect(xml, contains('<Calories>42</Calories>'));
      expect(xml, contains('<LatitudeDegrees>0.001000</LatitudeDegrees>'));
      // Second point's cumulative distance should equal the haversine segment.
      expect(xml, contains('<DistanceMeters>111.2</DistanceMeters>'));
    });
  });

  group('RideBloc', () {
    test('filters low-accuracy points, tracks metrics, and persists unit preference', () async {
      final repo = FakeRideRepository()..storedIsMetric = false;
      final bloc = RideBloc(repository: repo);

      bloc.add(const RideInitialized());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.isMetric, isFalse);

      bloc.add(const RideUnitsToggled());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.isMetric, isTrue);
      expect(repo.storedIsMetric, isTrue);

      bloc.add(const RideStarted());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.status, RideStatus.recording);

      // Low accuracy (> 35m) ignored.
      repo.emitPoint(
        const TrackPoint(
          lat: 0.0,
          lon: 0.0,
          altitude: 10.0,
          speedMps: 5.0,
          accuracy: 50.0,
          timestampMs: 1000,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.points, isEmpty);

      // First valid point.
      repo.emitPoint(
        const TrackPoint(
          lat: 0.0,
          lon: 0.0,
          altitude: 10.0,
          speedMps: 4.0,
          accuracy: 5.0,
          timestampMs: 2000,
        ),
      );
      // Second valid point ~111m north over 10s (11.1 m/s geometric), +5m
      // altitude, but the provider reports 8 m/s. Distance now integrates the
      // provider's (lower-noise) speed over dt rather than the raw position
      // delta, so it tracks the reported 8 m/s, not the geometric 11.1 m/s.
      repo.emitPoint(
        const TrackPoint(
          lat: 0.001,
          lon: 0.0,
          altitude: 15.0,
          speedMps: 8.0,
          accuracy: 5.0,
          timestampMs: 12000,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(bloc.state.points.length, 2);
      expect(bloc.state.distanceMeters, closeTo(80.0, 1.0));
      expect(bloc.state.maxSpeedMps, 8.0);
      expect(bloc.state.elevationGainMeters, 5.0);

      // Tiny stationary GPS drift (~2.2m, 0.5 m/s) must be ignored & speed clamped to 0.
      repo.emitPoint(
        const TrackPoint(
          lat: 0.00102,
          lon: 0.0,
          altitude: 15.0,
          speedMps: 0.5,
          accuracy: 10.0,
          timestampMs: 14000,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(bloc.state.points.length, 2);
      expect(bloc.state.distanceMeters, closeTo(80.0, 1.0));
      expect(bloc.state.currentSpeedMps, 0.0);

      bloc.add(const RideStopped());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.status, RideStatus.idle);
      expect(bloc.state.lastSavedRide, isNotNull);

      await bloc.close();
      await repo.dispose();
    });

    test('RideDiscarded resets state without saving to repository', () async {
      final repo = FakeRideRepository();
      final bloc = RideBloc(repository: repo);

      bloc.add(const RideStarted());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      repo.emitPoint(
        const TrackPoint(
          lat: 0.0,
          lon: 0.0,
          altitude: 10.0,
          speedMps: 4.0,
          accuracy: 5.0,
          timestampMs: 2000,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      bloc.add(const RideDiscarded());
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(bloc.state.status, RideStatus.idle);
      expect(bloc.state.lastSavedRide, isNull);
      expect(await repo.listRides(), isEmpty);

      await bloc.close();
      await repo.dispose();
    });

    test('RideActivityTypeChanged is ignored once recording has started', () async {
      final repo = FakeRideRepository();
      final bloc = RideBloc(repository: repo);

      bloc.add(const RideActivityTypeChanged(ActivityType.runWalk));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.activityType, ActivityType.runWalk);

      bloc.add(const RideStarted());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.activityType, ActivityType.runWalk);

      bloc.add(const RideActivityTypeChanged(ActivityType.cycling));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.activityType, ActivityType.runWalk);

      await bloc.close();
      await repo.dispose();
    });

    test('run/walk mode accepts walking-pace movement cycling mode would reject', () async {
      final repo = FakeRideRepository();
      final bloc = RideBloc(repository: repo);

      bloc.add(const RideActivityTypeChanged(ActivityType.runWalk));
      bloc.add(const RideStarted());
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // ~0.7 m/s walking pace: below cycling's 1.2 m/s movement floor but
      // above run/walk's much lower one.
      repo.emitPoint(
        const TrackPoint(
          lat: 0.0,
          lon: 0.0,
          altitude: 10.0,
          speedMps: 0.7,
          accuracy: 5.0,
          timestampMs: 1000,
        ),
      );
      repo.emitPoint(
        const TrackPoint(
          lat: 0.00005,
          lon: 0.0,
          altitude: 10.0,
          speedMps: 0.7,
          accuracy: 5.0,
          timestampMs: 9000,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(bloc.state.points.length, 2);
      expect(bloc.state.distanceMeters, greaterThan(0.0));
      expect(bloc.state.caloriesKcal, greaterThan(0.0));

      await bloc.close();
      await repo.dispose();
    });

    test('rejects NaN, out-of-range coordinates, and negative accuracy', () async {
      final repo = FakeRideRepository();
      final bloc = RideBloc(repository: repo);

      bloc.add(const RideStarted());
      await Future<void>.delayed(const Duration(milliseconds: 20));

      for (final bad in const [
        TrackPoint(lat: double.nan, lon: 0, altitude: 0, speedMps: 5, accuracy: 5, timestampMs: 1000),
        TrackPoint(lat: 91.0, lon: 0, altitude: 0, speedMps: 5, accuracy: 5, timestampMs: 2000),
        TrackPoint(lat: 0, lon: -181.0, altitude: 0, speedMps: 5, accuracy: 5, timestampMs: 3000),
        TrackPoint(lat: 0, lon: 0, altitude: 0, speedMps: 5, accuracy: -1.0, timestampMs: 4000),
      ]) {
        repo.emitPoint(bad);
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.points, isEmpty);

      await bloc.close();
      await repo.dispose();
    });
  });

  testWidgets('RouteCanvas renders 1200+ points smoothly with stride sampling', (tester) async {
    final manyPoints = List.generate(
      1200,
      (i) => TrackPoint(
        lat: 37.77 + i * 0.0001,
        lon: -122.41 + i * 0.0001,
        altitude: 10.0,
        speedMps: 6.0,
        accuracy: 4.0,
        timestampMs: 1700000000000 + i * 1000,
      ),
    );
    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: Center(child: RouteCanvas(points: manyPoints)),
        ),
      ),
    );
    expect(find.byType(RouteCanvas), findsOneWidget);
  });

  testWidgets('RouteCanvas flags an out-and-back route as revisited', (tester) async {
    // Ride due north then back along the same road — every outbound cell
    // gets visited again on the return leg.
    final outbound = List.generate(
      20,
      (i) => TrackPoint(
        lat: 37.77 + i * 0.0002,
        lon: -122.41,
        altitude: 10.0,
        speedMps: 6.0,
        accuracy: 4.0,
        timestampMs: 1700000000000 + i * 1000,
      ),
    );
    final inbound = List.generate(
      20,
      (i) => outbound[outbound.length - 1 - i],
    );
    final outAndBack = [...outbound, ...inbound];

    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: Center(child: RouteCanvas(points: outAndBack)),
        ),
      ),
    );

    expect(
      find.bySemanticsLabel(RegExp(r'ridden more than once')),
      findsOneWidget,
    );
  });

  testWidgets('RouteCanvas does not flag a simple one-way route', (tester) async {
    final oneWay = List.generate(
      20,
      (i) => TrackPoint(
        lat: 37.77 + i * 0.0002,
        lon: -122.41,
        altitude: 10.0,
        speedMps: 6.0,
        accuracy: 4.0,
        timestampMs: 1700000000000 + i * 1000,
      ),
    );

    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: Center(child: RouteCanvas(points: oneWay)),
        ),
      ),
    );

    expect(
      find.bySemanticsLabel(RegExp(r'ridden more than once')),
      findsNothing,
    );
  });

  group('effortSegments', () {
    test('a steep climb segment classifies as higher effort than a flat one',
        () {
      final points = [
        // Flat, steady cruising.
        const TrackPoint(
          lat: 0.0,
          lon: 0.0,
          altitude: 0.0,
          speedMps: 4.0,
          accuracy: 4.0,
          timestampMs: 0,
        ),
        const TrackPoint(
          lat: 0.00009,
          lon: 0.0,
          altitude: 0.0,
          speedMps: 4.0,
          accuracy: 4.0,
          timestampMs: 10000,
        ),
        // Same horizontal pace, but climbing steeply.
        const TrackPoint(
          lat: 0.00018,
          lon: 0.0,
          altitude: 8.0,
          speedMps: 4.0,
          accuracy: 4.0,
          timestampMs: 20000,
        ),
      ];

      final segments = effortSegments(points, 75.0);
      expect(segments.length, 2);
      expect(segments[1].zone.index, greaterThanOrEqualTo(segments[0].zone.index));
    });

    test('returns no segments for fewer than two points', () {
      expect(effortSegments(const [], 75.0), isEmpty);
      expect(
        effortSegments(
          const [
            TrackPoint(
              lat: 0,
              lon: 0,
              altitude: 0,
              speedMps: 0,
              accuracy: 4,
              timestampMs: 0,
            ),
          ],
          75.0,
        ),
        isEmpty,
      );
    });
  });

  testWidgets('EffortTimeline shows an empty state with no points', (tester) async {
    await tester.pumpWidget(
      const CupertinoApp(
        home: CupertinoPageScaffold(
          child: Center(child: EffortTimeline(points: [], riderWeightKg: 75.0)),
        ),
      ),
    );

    expect(find.textContaining('Effort breakdown will appear'), findsOneWidget);
  });

  testWidgets('EffortTimeline renders an effort summary for a real ride', (tester) async {
    final points = List.generate(
      10,
      (i) => TrackPoint(
        lat: 37.77 + i * 0.0002,
        lon: -122.41,
        altitude: i * 2.0,
        speedMps: 5.0,
        accuracy: 4.0,
        timestampMs: 1700000000000 + i * 5000,
      ),
    );

    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: Center(child: EffortTimeline(points: points, riderWeightKg: 75.0)),
        ),
      ),
    );

    // One breakdown row per zone, each with its threshold.
    expect(find.textContaining('High  above 130%', findRichText: true), findsOneWidget);
    expect(find.textContaining('Moderate  70–130%', findRichText: true), findsOneWidget);
    expect(find.textContaining('Low  below 70%', findRichText: true), findsOneWidget);
    expect(find.text('% of your typical effort'), findsOneWidget);
  });

  testWidgets('CycleTrackApp renders Semantics and scales at 2.0x without overflow', (tester) async {
    final repo = FakeRideRepository();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
        child: CycleTrackApp(repository: repo),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ride'), findsWidgets);
    expect(find.text('History'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'This week: 0\.00 km')), findsOneWidget);

    // The main action is pinned on screen, no scrolling needed.
    expect(find.text('Start Ride').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Start Ride'));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp(r'Status: Recording\. Current speed: 0\.0 km/h')),
      findsOneWidget,
    );
    expect(find.text('Pause').hitTestable(), findsOneWidget);
    expect(find.text('Finish').hitTestable(), findsOneWidget);

    await repo.dispose();
  });

  testWidgets('LiveRideScreen toggles full-screen GPS mode and hides tab bar', (tester) async {
    final repo = FakeRideRepository();
    await tester.pumpWidget(CycleTrackApp(repository: repo));
    await tester.pumpAndSettle();

    expect(find.text('History'), findsOneWidget);

    // Turned on in Settings, left from the Ride tab.
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CupertinoSwitch).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ride'));
    await tester.pumpAndSettle();

    expect(find.text('Exit full screen'), findsOneWidget);
    expect(find.text('History'), findsNothing);

    await tester.tap(find.text('Exit full screen'));
    await tester.pumpAndSettle();

    expect(find.text('History'), findsOneWidget);

    await repo.dispose();
  });

  testWidgets('Settings tab displays permission statuses and options', (tester) async {
    final repo = FakeRideRepository();
    await tester.pumpWidget(CycleTrackApp(repository: repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Location Access'), findsOneWidget);
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Device GPS'), findsOneWidget);
    expect(find.text('Granted'), findsOneWidget);
    expect(find.text('Full-Screen GPS Mode'), findsOneWidget);

    await repo.dispose();
  });
}
