// A bad first fix (a cached "last known location" or a GPS jump) must not
// add phantom distance at the start of a ride.
import 'package:cycle_track/domain/entities/ride.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_bloc.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_event.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_ride_repository.dart';

const _originLat = 40.7700;
const _originLon = -73.9654;
const _metersPerDegreeLat = 111195.0;

TrackPoint _fix(double northM, int timestampMs, {double speedMps = 5.0}) =>
    TrackPoint(
      lat: _originLat + northM / _metersPerDegreeLat,
      lon: _originLon,
      altitude: 10,
      speedMps: speedMps,
      accuracy: 5,
      timestampMs: timestampMs,
      speedAccuracy: 0.3,
      hasSpeed: true,
    );

void main() {
  late FakeRideRepository repo;
  late RideBloc bloc;
  late int t;

  Future<void> send(TrackPoint p) async {
    repo.emitPoint(p);
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }

  /// Rides north at 5 m/s from [fromM] for [seconds], one fix per second.
  Future<double> ride(double fromM, int seconds) async {
    var pos = fromM;
    for (var i = 0; i < seconds; i++) {
      pos += 5;
      t += 1000;
      await send(_fix(pos, t));
    }
    return pos;
  }

  setUp(() async {
    repo = FakeRideRepository();
    bloc = RideBloc(repository: repo);
    bloc.add(const RideStarted());
    await Future<void>.delayed(const Duration(milliseconds: 5));
    t = DateTime.now().millisecondsSinceEpoch;
  });

  tearDown(() async {
    await bloc.close();
    await repo.dispose();
  });

  test(
    'a recent bad first fix is replaced once two fixes agree elsewhere',
    () async {
      // A bad first fix 600 m off, then real fixes.
      await send(_fix(-600, t - 2000, speedMps: 0));
      await send(_fix(0, t));
      await ride(0, 10);

      expect(bloc.state.distanceMeters, closeTo(50, 2));
      // The route no longer starts at the bad position.
      expect(bloc.state.points.first.lat, closeTo(_originLat, 1e-5));
      // Waiting a long time must not let the jump sneak in later either.
      t += 120000;
      await send(_fix(55, t, speedMps: 0));
      await ride(55, 3);
      expect(bloc.state.distanceMeters, lessThan(80));
    },
  );

  test('a single glitch mid-ride is ignored and riding carries on', () async {
    await send(_fix(0, t));
    final pos = await ride(0, 10);
    await send(_fix(pos + 800, t + 500)); // one wild fix between two good ones
    await ride(pos, 10);

    expect(bloc.state.distanceMeters, closeTo(100, 3));
  });

  test(
    'riding off after a stop adds only the distance actually moved',
    () async {
      await send(_fix(0, t));
      final pos = await ride(0, 10); // 50 m
      final movingBefore = bloc.state.movingDurationMs;
      // Stand at the lights for 60 s.
      for (var i = 0; i < 60; i++) {
        t += 1000;
        await send(_fix(pos, t, speedMps: 0));
      }
      await ride(pos, 4); // 20 m more

      expect(bloc.state.distanceMeters, closeTo(70, 3));
      // Riding off adds seconds of moving time, not the whole minute stopped.
      expect(bloc.state.movingDurationMs - movingBefore, lessThan(6000));
    },
  );

  test(
    'pulling away after a stop is noticed quickly even with no speed reading',
    () async {
      // Some providers report hasSpeed with a constant 0.0 placeholder, so
      // movement must be judged from position alone.
      await send(_fix(0, t, speedMps: 0));
      var pos = 0.0;
      for (var i = 0; i < 10; i++) {
        pos += 5;
        t += 1000;
        await send(_fix(pos, t, speedMps: 0));
      }
      for (var i = 0; i < 20; i++) {
        t += 1000;
        await send(_fix(pos, t, speedMps: 0));
      }
      final before = bloc.state.distanceMeters;
      for (var i = 0; i < 3; i++) {
        pos += 5;
        t += 1000;
        await send(_fix(pos, t, speedMps: 0));
      }
      // Counted within three fixes of pulling away, not ten seconds later.
      expect(bloc.state.distanceMeters - before, greaterThanOrEqualTo(10));
    },
  );

  test('a stop with no fixes at all still adds no phantom distance', () async {
    await send(_fix(0, t));
    final pos = await ride(0, 10); // 50 m
    final movingBefore = bloc.state.movingDurationMs;
    // Android sends nothing while the rider stands still for 60 s...
    t += 60000;
    // ...then they ride off at 5 m/s.
    await ride(pos, 4); // 20 m more

    expect(bloc.state.distanceMeters, closeTo(70, 3));
    expect(bloc.state.movingDurationMs - movingBefore, lessThan(6000));
  });

  test(
    'a signal gap while riding (tunnel) still counts the distance ridden',
    () async {
      await send(_fix(0, t));
      final pos = await ride(0, 10); // 50 m
      // 20 s with no fixes while riding on at 5 m/s: 100 m.
      t += 20000;
      await send(_fix(pos + 100, t));
      expect(bloc.state.distanceMeters, closeTo(150, 3));
    },
  );
}
