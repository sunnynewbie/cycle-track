// Spoken ride updates: what is said, when, and the Settings switches.
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:cycle_track/core/utils/voice_messages.dart';
import 'package:cycle_track/domain/entities/activity_type.dart';
import 'package:cycle_track/domain/entities/ride.dart';
import 'package:cycle_track/main.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_bloc.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_event.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_ride_repository.dart';

class _Harness {
  _Harness({bool distance = false, bool events = false}) {
    repo
      ..storedAnnounceDistance = distance
      ..storedAnnounceEvents = events;
    bloc = RideBloc(repository: repo, now: () => clock);
  }

  final repo = FakeRideRepository();
  late final RideBloc bloc;
  DateTime clock = DateTime(2026, 1, 1, 8);
  double _northM = 0;

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 2));

  Future<void> send(RideEvent event) async {
    bloc.add(event);
    await settle();
  }

  Future<void> start() async {
    await send(const RideInitialized());
    await send(const RideStarted());
  }

  Future<void> fix({required int seconds, double moveM = 0}) async {
    clock = clock.add(Duration(seconds: seconds));
    _northM += moveM;
    repo.emitPoint(
      TrackPoint(
        lat: 40.0 + _northM / 111195.0,
        lon: -73.0,
        altitude: 10,
        speedMps: moveM / seconds,
        accuracy: 5,
        timestampMs: clock.millisecondsSinceEpoch,
        speedAccuracy: 0.3,
      ),
    );
    await settle();
    await send(const RideTicked());
  }

  /// Rides north at 10 m/s. The first fix only sets the starting point.
  Future<void> ride(double meters) async {
    for (var done = 0.0; done < meters; done += 100) {
      await fix(seconds: 10, moveM: 100);
    }
  }

  Future<void> dispose() async {
    await bloc.close();
    await repo.dispose();
  }
}

void main() {
  test('durations are spoken naturally', () {
    expect(spokenDuration(Duration.zero), '0 seconds');
    expect(spokenDuration(const Duration(minutes: 1, seconds: 1)), '1 minute 1 second');
    expect(spokenDuration(const Duration(minutes: 5)), '5 minutes');
    expect(
      spokenDuration(const Duration(hours: 1, minutes: 9, seconds: 11)),
      '1 hour 9 minutes',
    );
  });

  test('says nothing while both settings are off', () async {
    final h = _Harness();
    await h.start();
    await h.ride(1300);
    await h.send(const RidePaused());
    await h.send(const RideResumed());
    await h.send(const RideStopped());
    expect(h.repo.spoken, isEmpty);
    await h.dispose();
  });

  test('announces each kilometer once, and no ride events', () async {
    final h = _Harness(distance: true);
    await h.start();
    await h.ride(2500);
    expect(h.repo.spoken, hasLength(2));
    expect(h.repo.spoken.first, startsWith('1 kilometer. Time, 1 minute'));
    expect(h.repo.spoken.first, contains('kilometers per hour'));
    expect(h.repo.spoken.last, startsWith('2 kilometers. '));

    await h.send(const RidePaused());
    await h.send(const RideStopped());
    expect(h.repo.spoken, hasLength(2));
    await h.dispose();
  });

  test('announces miles for a rider using miles', () async {
    final h = _Harness(distance: true);
    h.repo.storedIsMetric = false;
    await h.start();
    await h.ride(1500);
    expect(h.repo.spoken, isEmpty);
    await h.ride(400);
    expect(h.repo.spoken.single, startsWith('1 mile. '));
    expect(h.repo.spoken.single, contains('miles per hour'));
    await h.dispose();
  });

  test('switching units mid-ride does not trigger an announcement', () async {
    final h = _Harness(distance: true);
    h.repo.storedIsMetric = false;
    await h.start();
    await h.ride(1500);
    await h.send(const RideUnitsToggled());
    expect(h.repo.spoken, isEmpty);
    await h.ride(800);
    expect(h.repo.spoken.single, startsWith('2 kilometers. '));
    await h.dispose();
  });

  test('announces start, pause, resume and a finish summary', () async {
    final h = _Harness(events: true);
    await h.start();
    await h.ride(1200);
    await h.send(const RidePaused());
    await h.send(const RideResumed());
    await h.send(const RideStopped());
    expect(h.repo.spoken, hasLength(4));
    expect(h.repo.spoken.take(3), ['Ride started.', 'Ride paused.', 'Ride resumed.']);
    expect(
      h.repo.spoken.last,
      startsWith('Ride finished. 1.10 kilometers in 2 minutes. Average speed, '),
    );
    await h.dispose();
  });

  test('announces auto-pause and a discard, and calls a run a workout', () async {
    final h = _Harness(events: true);
    await h.send(const RideActivityTypeChanged(ActivityType.runWalk));
    await h.start();
    for (var i = 0; i < 13; i++) {
      await h.fix(seconds: 1);
    }
    await h.send(const RideDiscarded());
    expect(h.repo.spoken, ['Workout started.', 'Auto-paused.', 'Workout discarded.']);
    await h.dispose();
  });

  group('Settings', () {
    Finder switchFor(String title) => find.descendant(
          of: find.ancestor(of: find.text(title), matching: find.byType(Row)).first,
          matching: find.byType(CupertinoSwitch),
        );

    bool isOn(WidgetTester tester, String title) =>
        tester.widget<CupertinoSwitch>(switchFor(title)).value;

    Future<void> tapSwitch(WidgetTester tester, String title) async {
      await tester.ensureVisible(switchFor(title));
      await tester.pumpAndSettle();
      await tester.tap(switchFor(title));
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester, FakeRideRepository repo) async {
      await tester.pumpWidget(CycleTrackApp(repository: repo));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();
    }

    testWidgets('both are on at first and switch independently', (tester) async {
      final repo = FakeRideRepository();
      await open(tester, repo);
      expect(isOn(tester, 'Announce Kilometers'), isTrue);
      expect(isOn(tester, 'Announce Ride Events'), isTrue);

      await tapSwitch(tester, 'Announce Kilometers');
      expect(repo.storedAnnounceDistance, isFalse);
      expect(repo.storedAnnounceEvents, isTrue);
      expect(repo.spoken, isEmpty);

      // Turning it back on plays a sample.
      await tapSwitch(tester, 'Announce Kilometers');
      expect(repo.storedAnnounceDistance, isTrue);
      expect(repo.spoken, ['Distance announcements on.']);
      await repo.dispose();
    });

    testWidgets('explains and stays off when the phone cannot speak', (tester) async {
      final repo = FakeRideRepository()
        ..simulateNoSpeechEngine = true
        ..storedAnnounceEvents = false;
      await open(tester, repo);

      await tapSwitch(tester, 'Announce Ride Events');
      expect(find.text('Voice Unavailable'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(repo.storedAnnounceEvents, isFalse);
      expect(isOn(tester, 'Announce Ride Events'), isFalse);
      await repo.dispose();
    });
  });
}
