import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:cycle_track/core/utils/gpx_exporter.dart';
import 'package:cycle_track/core/utils/ride_math.dart';
import 'package:cycle_track/domain/entities/ride.dart';
import 'package:cycle_track/domain/repositories/ride_repository.dart';
import 'package:cycle_track/main.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_bloc.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_event.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_state.dart';
import 'package:cycle_track/presentation/widgets/route_canvas.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRideRepository implements RideRepository {
  final _controller = StreamController<TrackPoint>.broadcast();
  final List<Ride> _rides = [];
  int _nextId = 1;
  bool storedIsMetric = true;

  @override
  Future<bool> ensureLocationReady() async => true;

  @override
  Future<bool> checkLocationPermission() async => true;

  @override
  Future<bool> requestLocationPermission() async => true;

  @override
  Future<bool> checkNotificationPermission() async => true;

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<bool> isGpsEnabled() async => true;

  @override
  Future<void> openLocationSettings() async {}

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<void> startTracking() async {}

  @override
  Future<void> pauseTracking() async {}

  @override
  Future<void> resumeTracking() async {}

  @override
  Future<void> stopTracking() async {}

  @override
  Future<void> updateLiveNotification(String summary) async {}

  @override
  Future<void> shareGpx(String fileName, String content) async {}

  @override
  Stream<TrackPoint> get locationStream => _controller.stream;

  void emitPoint(TrackPoint point) => _controller.add(point);

  @override
  Future<bool> getIsMetric() async => storedIsMetric;

  @override
  Future<void> setIsMetric(bool isMetric) async {
    storedIsMetric = isMetric;
  }

  @override
  Future<int> saveRide(Ride ride, List<TrackPoint> points) async {
    final id = _nextId++;
    _rides.add(
      Ride(
        id: id,
        startedAtMs: ride.startedAtMs,
        endedAtMs: ride.endedAtMs,
        durationMs: ride.durationMs,
        distanceMeters: ride.distanceMeters,
        avgSpeedMps: ride.avgSpeedMps,
        maxSpeedMps: ride.maxSpeedMps,
        elevationGainMeters: ride.elevationGainMeters,
      ),
    );
    return id;
  }

  @override
  Future<List<Ride>> listRides() async => List.unmodifiable(_rides);

  @override
  Future<List<TrackPoint>> getRidePoints(int rideId) async => const [];

  @override
  Future<void> deleteRide(int rideId) async {
    _rides.removeWhere((r) => r.id == rideId);
  }

  Future<void> dispose() => _controller.close();
}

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

  group('RideBloc', () {
    test('filters low-accuracy points, tracks metrics, and persists unit preference', () async {
      final repo = _FakeRideRepository()..storedIsMetric = false;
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
      // Second valid point ~111m north over 10s (11.1 m/s), +5m altitude, 8 m/s.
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
      expect(bloc.state.distanceMeters, closeTo(111.2, 1.0));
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
      expect(bloc.state.distanceMeters, closeTo(111.2, 1.0));
      expect(bloc.state.currentSpeedMps, 0.0);

      bloc.add(const RideStopped());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(bloc.state.status, RideStatus.idle);
      expect(bloc.state.lastSavedRide, isNotNull);

      await bloc.close();
      await repo.dispose();
    });

    test('RideDiscarded resets state without saving to repository', () async {
      final repo = _FakeRideRepository();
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

    test('rejects NaN, out-of-range coordinates, and negative accuracy', () async {
      final repo = _FakeRideRepository();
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

  testWidgets('CycleTrackApp renders Semantics and scales at 2.0x without overflow', (tester) async {
    final repo = _FakeRideRepository();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
        child: CycleTrackApp(repository: repo),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ride'), findsWidgets);
    expect(find.text('History'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Status: Ready\. Current speed: 0\.0 km/h')), findsOneWidget);

    await tester.tap(find.text('mi'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp(r'Status: Ready\. Current speed: 0\.0 mph')), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Start Ride'), 200);
    expect(find.text('Start Ride'), findsOneWidget);

    await repo.dispose();
  });

  testWidgets('LiveRideScreen toggles full-screen GPS mode and hides tab bar', (tester) async {
    final repo = _FakeRideRepository();
    await tester.pumpWidget(CycleTrackApp(repository: repo));
    await tester.pumpAndSettle();

    expect(find.text('History'), findsOneWidget);

    await tester.tap(find.byIcon(CupertinoIcons.fullscreen));
    await tester.pumpAndSettle();

    expect(find.text('Exit'), findsOneWidget);
    expect(find.text('History'), findsNothing);

    await tester.tap(find.text('Exit'));
    await tester.pumpAndSettle();

    expect(find.text('History'), findsOneWidget);

    await repo.dispose();
  });

  testWidgets('Settings tab displays permission statuses and options', (tester) async {
    final repo = _FakeRideRepository();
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
