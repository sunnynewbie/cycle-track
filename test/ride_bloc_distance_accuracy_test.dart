// Drives the real RideBloc (not a reimplementation) through a synthetic
// track with a known true distance and realistic GPS jitter, to verify the
// speed-integration distance fix end-to-end through production code. Used
// in place of a live GPS-spoofed device/emulator demo, which was blocked by
// an Android emulator Play Services location-delivery quirk unrelated to
// this app's code.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:cycle_track/domain/entities/activity_type.dart';
import 'package:cycle_track/domain/entities/ride.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_bloc.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_event.dart';

import 'fakes/fake_ride_repository.dart';

void main() {
  group('RideBloc distance accuracy against known ground truth', () {
    Future<double> runSyntheticTrack({
      required ActivityType activityType,
      required double speedMps,
      required double gpsAccuracyM,
      int steps = 300,
      int seed = 99,
    }) async {
      final repo = FakeRideRepository();
      final bloc = RideBloc(repository: repo);
      bloc.add(const RideInitialized());
      await Future<void>.delayed(const Duration(milliseconds: 5));
      bloc.add(RideActivityTypeChanged(activityType));
      bloc.add(const RideStarted());
      await Future<void>.delayed(const Duration(milliseconds: 5));

      const originLat = 40.7829;
      const originLon = -73.9654;
      const earthRadiusM = 6371000.0;
      final rand = math.Random(seed);
      double gaussian(math.Random r) {
        final u1 = r.nextDouble().clamp(1e-9, 1.0);
        final u2 = r.nextDouble();
        return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
      }

      double trueDistance = 0.0;
      double curX = 0.0, curY = 0.0;
      var timestampMs = 1000;

      for (var i = 0; i < steps; i++) {
        curY += speedMps; // straight north line, 1 sample/sec.
        trueDistance += speedMps;

        final noisyX = curX + gaussian(rand) * gpsAccuracyM;
        final noisyY = curY + gaussian(rand) * gpsAccuracyM;
        final lat = originLat + (noisyY / earthRadiusM) * (180.0 / math.pi);
        final lon = originLon +
            (noisyX / (earthRadiusM * math.cos(originLat * math.pi / 180.0))) *
                (180.0 / math.pi);
        final reportedSpeed =
            math.max(0.0, speedMps + gaussian(rand) * 0.2);

        repo.emitPoint(
          TrackPoint(
            lat: lat,
            lon: lon,
            altitude: 10.0,
            speedMps: reportedSpeed,
            accuracy: gpsAccuracyM > 0 ? gpsAccuracyM : 1.0,
            timestampMs: timestampMs,
            speedAccuracy: 0.3,
            hasSpeed: true,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 2));
        timestampMs += 1000;
      }

      await Future<void>.delayed(const Duration(milliseconds: 20));
      final distance = bloc.state.distanceMeters;
      await bloc.close();
      return (distance - trueDistance) / trueDistance * 100.0;
    }

    test('running pace (2.8 m/s) stays within 5% error at realistic GPS noise', () async {
      final errPct = await runSyntheticTrack(
        activityType: ActivityType.runWalk,
        speedMps: 2.8,
        gpsAccuracyM: 8.0,
      );
      // ignore: avoid_print
      print('Running profile distance error: ${errPct.toStringAsFixed(2)}%');
      expect(errPct.abs(), lessThan(5.0));
    });

    test('cycling pace (7.0 m/s) stays within 5% error at realistic GPS noise', () async {
      final errPct = await runSyntheticTrack(
        activityType: ActivityType.cycling,
        speedMps: 7.0,
        gpsAccuracyM: 8.0,
      );
      // ignore: avoid_print
      print('Cycling profile distance error: ${errPct.toStringAsFixed(2)}%');
      expect(errPct.abs(), lessThan(5.0));
    });

    test('zero-noise control stays near-exact (sanity check on the harness itself)', () async {
      final errPct = await runSyntheticTrack(
        activityType: ActivityType.runWalk,
        speedMps: 2.8,
        gpsAccuracyM: 0.0,
      );
      // ignore: avoid_print
      print('Zero-noise control distance error: ${errPct.toStringAsFixed(2)}%');
      expect(errPct.abs(), lessThan(2.0));
    });

    test(
      'a provider reporting hasSpeed=true with an always-0.0 placeholder '
      'still accumulates real distance from position '
      '(found live on an Android emulator GNSS HAL)',
      () async {
        final repo = FakeRideRepository();
        final bloc = RideBloc(repository: repo);
        bloc.add(const RideInitialized());
        await Future<void>.delayed(const Duration(milliseconds: 5));
        bloc.add(const RideActivityTypeChanged(ActivityType.runWalk));
        bloc.add(const RideStarted());
        await Future<void>.delayed(const Duration(milliseconds: 5));

        const originLat = 37.7749;
        const originLon = -122.4194;
        const earthRadiusM = 6371000.0;
        const speedMps = 2.8;
        const steps = 25;
        var timestampMs = 1000;
        var curY = 0.0;

        for (var i = 0; i < steps; i++) {
          curY += speedMps;
          final lat = originLat + (curY / earthRadiusM) * (180.0 / math.pi);
          repo.emitPoint(
            TrackPoint(
              lat: lat,
              lon: originLon,
              altitude: 0.0,
              speedMps: 0.0, // always 0.0 — exactly the faulty-provider case.
              accuracy: 5.0,
              timestampMs: timestampMs,
              hasSpeed: true, // provider claims it's a real reading.
            ),
          );
          await Future<void>.delayed(const Duration(milliseconds: 2));
          timestampMs += 1000;
        }

        await Future<void>.delayed(const Duration(milliseconds: 20));
        final distance = bloc.state.distanceMeters;
        await bloc.close();

        final trueDistance = (steps - 1) * speedMps; // first fix sets anchor.
        // ignore: avoid_print
        print('Stale-zero-speed provider distance: $distance m '
            '(true ~$trueDistance m)');
        expect(distance, greaterThan(trueDistance * 0.9));
      },
    );
  });
}
