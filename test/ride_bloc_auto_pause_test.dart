// Drives the real RideBloc with a fake clock and synthetic GPS fixes to check
// auto-pause (stop for 10s) and auto-resume (2 moving fixes away from the
// stop point), without waiting in real time.
import 'package:cycle_track/domain/entities/ride.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_bloc.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_event.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_ride_repository.dart';

const _originLat = 40.7829;
const _originLon = -73.9654;
const _metersPerDegreeLat = 111195.0;

class _Harness {
  _Harness({bool autoPause = true}) {
    repo.storedAutoPause = autoPause;
    bloc = RideBloc(repository: repo, now: () => clock);
  }

  final repo = FakeRideRepository();
  late final RideBloc bloc;
  DateTime clock = DateTime(2026, 1, 1, 8);
  int get _timestampMs => clock.millisecondsSinceEpoch;

  RideState get state => bloc.state;

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 2));

  Future<void> start() async {
    bloc.add(const RideInitialized());
    await settle();
    bloc.add(const RideStarted());
    await settle();
  }

  /// Advances the clock by [seconds], sends a fix [northM] metres north of
  /// the origin (if given) and lets the 1s ticker run.
  Future<void> step({
    double? northM,
    double speedMps = 0.0,
    double accuracy = 5.0,
    int seconds = 1,
  }) async {
    clock = clock.add(Duration(seconds: seconds));
    if (northM != null) {
      repo.emitPoint(
        TrackPoint(
          lat: _originLat + northM / _metersPerDegreeLat,
          lon: _originLon,
          altitude: 10.0,
          speedMps: speedMps,
          accuracy: accuracy,
          timestampMs: _timestampMs,
          speedAccuracy: 0.3,
          hasSpeed: true,
        ),
      );
      await settle();
    }
    bloc.add(const RideTicked());
    await settle();
  }

  /// Rides north at 5 m/s for [seconds], starting from [fromM]. Returns the
  /// position reached.
  Future<double> ride({required double fromM, int seconds = 5}) async {
    var pos = fromM;
    for (var i = 0; i < seconds; i++) {
      pos += 5.0;
      await step(northM: pos, speedMps: 5.0);
    }
    return pos;
  }

  /// Stands at [atM] for [seconds], with fixes every second.
  Future<void> standStill({required double atM, required int seconds}) async {
    for (var i = 0; i < seconds; i++) {
      await step(northM: atM, speedMps: 0.0);
    }
  }

  Future<void> dispose() async {
    await bloc.close();
    await repo.dispose();
  }
}

void main() {
  group('RideBloc auto-pause', () {
    test('auto-pauses after 10s standing still, not before', () async {
      final h = _Harness();
      await h.start();
      final stopAt = await h.ride(fromM: 0);

      await h.standStill(atM: stopAt, seconds: 8);
      expect(h.state.status, RideStatus.recording);

      await h.standStill(atM: stopAt, seconds: 2);
      expect(h.state.status, RideStatus.paused);
      expect(h.state.isAutoPaused, isTrue);
      expect(h.repo.trackingCalls.last, 'autoPause');

      // The clock is frozen while auto-paused.
      final pausedElapsed = h.state.elapsedDuration;
      await h.standStill(atM: stopAt, seconds: 30);
      expect(h.state.elapsedDuration, pausedElapsed);
      await h.dispose();
    });

    for (final stopSeconds in [6, 60]) {
      test('a ${stopSeconds}s stop adds no phantom distance or time', () async {
        final h = _Harness();
        await h.start();
        final stopAt = await h.ride(fromM: 0, seconds: 10);
        final distanceBefore = h.state.distanceMeters;
        final movingBefore = h.state.movingDurationMs;

        // 6s stays recording; 60s auto-pauses and then resumes.
        await h.standStill(atM: stopAt, seconds: stopSeconds);
        expect(h.state.isAutoPaused, stopSeconds > 10);
        await h.ride(fromM: stopAt, seconds: 10); // 50 m more

        expect(h.state.status, RideStatus.recording);
        // Resuming from auto-pause may skip the first metres, never add any.
        expect(h.state.distanceMeters - distanceBefore, inInclusiveRange(30, 53));
        expect(
          h.state.movingDurationMs - movingBefore,
          lessThanOrEqualTo(11000),
        );
        await h.dispose();
      });
    }

    test('GPS drift at the stop does not resume the ride', () async {
      final h = _Harness();
      await h.start();
      final stopAt = await h.ride(fromM: 0);
      await h.standStill(atM: stopAt, seconds: 10);
      expect(h.state.isAutoPaused, isTrue);

      for (final jitter in [3.0, -2.0, 4.0, -3.0, 2.0, 5.0]) {
        await h.step(northM: stopAt + jitter, speedMps: 0.4);
      }
      expect(h.state.status, RideStatus.paused);
      expect(h.state.isAutoPaused, isTrue);
      await h.dispose();
    });

    test(
      'one moving fix is not enough; two in a row resume the ride',
      () async {
        final h = _Harness();
        await h.start();
        final stopAt = await h.ride(fromM: 0);
        await h.standStill(atM: stopAt, seconds: 10);
        final movingMsBefore = h.state.movingDurationMs;
        final distanceBefore = h.state.distanceMeters;

        // A long wait at the lights.
        await h.standStill(atM: stopAt, seconds: 60);

        await h.step(northM: stopAt + 12, speedMps: 5.0);
        expect(h.state.status, RideStatus.paused);

        await h.step(northM: stopAt + 17, speedMps: 5.0);
        expect(h.state.status, RideStatus.recording);
        expect(h.state.isAutoPaused, isFalse);
        expect(h.repo.trackingCalls.last, 'resume');

        // The 17m from the stop counts as distance, but the pause adds no
        // moving time.
        expect(h.state.distanceMeters - distanceBefore, closeTo(17, 1));
        expect(h.state.movingDurationMs, movingMsBefore);

        // And the ride carries on normally afterwards.
        await h.ride(fromM: stopAt + 17, seconds: 3);
        expect(h.state.distanceMeters - distanceBefore, closeTo(32, 2));
        expect(h.state.movingDurationMs, movingMsBefore + 3000);
        await h.dispose();
      },
    );

    test('lost GPS signal never auto-pauses', () async {
      final h = _Harness();
      await h.start();
      await h.ride(fromM: 0);

      for (var i = 0; i < 20; i++) {
        await h.step(); // no fixes at all, as in a tunnel
      }
      expect(h.state.status, RideStatus.recording);
      await h.dispose();
    });

    test('weak-accuracy fixes never auto-pause', () async {
      final h = _Harness();
      await h.start();
      final stopAt = await h.ride(fromM: 0);

      for (var i = 0; i < 20; i++) {
        await h.step(northM: stopAt, accuracy: 60.0);
      }
      expect(h.state.status, RideStatus.recording);
      await h.dispose();
    });

    test('with the setting off, standing still keeps recording', () async {
      final h = _Harness(autoPause: false);
      await h.start();
      expect(h.state.autoPauseEnabled, isFalse);
      final stopAt = await h.ride(fromM: 0);
      await h.standStill(atM: stopAt, seconds: 30);
      expect(h.state.status, RideStatus.recording);
      expect(h.repo.trackingCalls, isNot(contains('autoPause')));
      await h.dispose();
    });

    test(
      'turning the setting off while auto-paused resumes the ride',
      () async {
        final h = _Harness();
        await h.start();
        final stopAt = await h.ride(fromM: 0);
        await h.standStill(atM: stopAt, seconds: 10);
        expect(h.state.isAutoPaused, isTrue);

        h.bloc.add(const RideAutoPauseToggled());
        await h.settle();
        await h.settle();
        expect(h.state.autoPauseEnabled, isFalse);
        expect(h.state.status, RideStatus.recording);
        expect(h.state.isAutoPaused, isFalse);
        expect(h.repo.storedAutoPause, isFalse);
        await h.dispose();
      },
    );

    test('tapping Resume while auto-paused resumes right away', () async {
      final h = _Harness();
      await h.start();
      final stopAt = await h.ride(fromM: 0);
      await h.standStill(atM: stopAt, seconds: 10);

      h.bloc.add(const RideResumed());
      await h.settle();
      expect(h.state.status, RideStatus.recording);
      expect(h.state.isAutoPaused, isFalse);
      await h.dispose();
    });

    test('a manual pause never resumes by itself', () async {
      final h = _Harness();
      await h.start();
      final stopAt = await h.ride(fromM: 0);

      h.bloc.add(const RidePaused());
      await h.settle();
      expect(h.state.status, RideStatus.paused);
      expect(h.state.isAutoPaused, isFalse);
      expect(h.repo.trackingCalls.last, 'pause');

      await h.ride(fromM: stopAt, seconds: 5);
      expect(h.state.status, RideStatus.paused);
      await h.dispose();
    });

    test(
      'after a manual resume, the paused gap is not counted as moving time',
      () async {
        final h = _Harness();
        await h.start();
        final stopAt = await h.ride(fromM: 0);
        final movingMsBefore = h.state.movingDurationMs;

        h.bloc.add(const RidePaused());
        await h.settle();
        h.clock = h.clock.add(const Duration(minutes: 5));
        h.bloc.add(const RideResumed());
        await h.settle();

        await h.ride(fromM: stopAt + 50, seconds: 3);
        // First fix after resume starts fresh; the next two add 1s each.
        expect(h.state.movingDurationMs, movingMsBefore + 2000);
        await h.dispose();
      },
    );
  });
}
