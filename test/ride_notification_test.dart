// Ride notification behaviour: asking for notification permission when a
// ride starts, the short "chip" text sent for Android 16+ Live Updates, and
// the Live Updates row in Settings.
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:cycle_track/domain/entities/ride.dart';
import 'package:cycle_track/domain/repositories/ride_repository.dart';
import 'package:cycle_track/main.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_bloc.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_event.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_ride_repository.dart';

const _originLat = 40.7829;
const _originLon = -73.9654;
const _metersPerDegreeLat = 111195.0;

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 2));

void main() {
  group('Notification permission at ride start', () {
    test('asks when it is off; the ride still records and a banner explains',
        () async {
      final repo = FakeRideRepository()..simulateNotificationsDenied = true;
      final bloc = RideBloc(repository: repo);
      bloc.add(const RideStarted());
      await _settle();

      expect(repo.notificationPermissionRequests, 1);
      expect(bloc.state.status, RideStatus.recording);
      expect(bloc.state.errorMessage, RideBloc.notificationsOffMessage);
      await bloc.close();
      await repo.dispose();
    });

    test('does not ask or warn when notifications are already allowed',
        () async {
      final repo = FakeRideRepository();
      final bloc = RideBloc(repository: repo);
      bloc.add(const RideStarted());
      await _settle();

      expect(repo.notificationPermissionRequests, 0);
      expect(bloc.state.status, RideStatus.recording);
      expect(bloc.state.errorMessage, isNull);
      await bloc.close();
      await repo.dispose();
    });
  });

  group('Live Update chip text', () {
    late FakeRideRepository repo;
    late RideBloc bloc;
    late DateTime clock;

    Future<void> fix(double northM, double speedMps) async {
      clock = clock.add(const Duration(seconds: 1));
      repo.emitPoint(
        TrackPoint(
          lat: _originLat + northM / _metersPerDegreeLat,
          lon: _originLon,
          altitude: 10,
          speedMps: speedMps,
          accuracy: 5,
          timestampMs: clock.millisecondsSinceEpoch,
          speedAccuracy: 0.3,
          hasSpeed: true,
        ),
      );
      await _settle();
    }

    setUp(() async {
      repo = FakeRideRepository();
      clock = DateTime(2026, 1, 1, 8);
      bloc = RideBloc(repository: repo, now: () => clock);
      bloc.add(const RideInitialized());
      await _settle();
    });

    tearDown(() async {
      await bloc.close();
      await repo.dispose();
    });

    test('shows whole-number speed with units, e.g. "18 km/h"', () async {
      bloc.add(const RideStarted());
      await _settle();
      for (var i = 1; i <= 8; i++) {
        await fix(i * 5.0, 5.0); // 5 m/s = 18 km/h
      }
      final last = repo.notificationUpdates.last;
      expect(last.chipText, '18 km/h');
      expect(last.summary, startsWith('18.0 km/h • '));
    });

    test('uses mph when the rider uses imperial units', () async {
      bloc.add(const RideUnitsToggled());
      await _settle();
      bloc.add(const RideStarted());
      await _settle();
      for (var i = 1; i <= 8; i++) {
        await fix(i * 5.0, 5.0); // 5 m/s ≈ 11 mph
      }
      expect(repo.notificationUpdates.last.chipText, '11 mph');
    });

    test('drops to 0 when the rider stops (before auto-pause kicks in)',
        () async {
      bloc.add(const RideStarted());
      await _settle();
      for (var i = 1; i <= 4; i++) {
        await fix(i * 5.0, 5.0);
      }
      for (var i = 0; i < 5; i++) {
        await fix(20.0, 0.0);
      }
      expect(repo.notificationUpdates.last.chipText, '0 km/h');
    });
  });

  group('Live Updates row in Settings', () {
    Future<void> openSettings(WidgetTester tester, FakeRideRepository repo) async {
      await tester.pumpWidget(CycleTrackApp(repository: repo));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();
    }

    testWidgets('shows On when allowed, and opens the system setting',
        (tester) async {
      final repo = FakeRideRepository();
      await openSettings(tester, repo);

      expect(find.text('Live Updates'), findsOneWidget);
      expect(find.text('On'), findsOneWidget);

      await tester.ensureVisible(find.text('Live Updates'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Live Updates'));
      await tester.pumpAndSettle();
      expect(repo.openedLiveUpdatesSettings, isTrue);
      await repo.dispose();
    });

    testWidgets('shows Off when the rider turned Live Updates off',
        (tester) async {
      final repo = FakeRideRepository()
        ..liveUpdatesStatus = LiveUpdatesStatus.blocked;
      await openSettings(tester, repo);

      expect(find.text('Live Updates'), findsOneWidget);
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Live Updates'),
            matching: find.byType(Row),
          ).first,
          matching: find.text('Off'),
        ),
        findsOneWidget,
      );
      await repo.dispose();
    });

    testWidgets('is hidden before Android 16, which has no Live Updates',
        (tester) async {
      final repo = FakeRideRepository()
        ..liveUpdatesStatus = LiveUpdatesStatus.unsupported;
      await openSettings(tester, repo);

      expect(find.text('Live Updates'), findsNothing);
      await repo.dispose();
    });
  });
}
