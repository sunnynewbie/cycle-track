// The hill profile: distances agree with the ride, pauses are left out, and
// touching the chart reads out that moment and marks it on the map.
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:cycle_track/core/utils/hill_samples.dart';
import 'package:cycle_track/domain/entities/ride.dart';
import 'package:cycle_track/domain/repositories/ride_repository.dart';
import 'package:cycle_track/presentation/bloc/ride/ride_bloc.dart';
import 'package:cycle_track/presentation/screens/ride_detail_screen.dart';
import 'package:cycle_track/presentation/widgets/hill_profile.dart';
import 'package:cycle_track/presentation/widgets/route_canvas.dart';
import 'package:cycle_track/presentation/widgets/share_card.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_ride_repository.dart';

/// North at 10 m/s, one fix a second, climbing 1 m every 10 fixes.
List<TrackPoint> _climb(int count, {int pauseAfter = -1}) {
  var t = 0;
  return List.generate(count, (i) {
    if (i == pauseAfter) t += 600000;
    return TrackPoint(
      lat: i * 10 / 111195.0,
      lon: 0,
      altitude: 100 + i / 10,
      speedMps: 10,
      accuracy: 4,
      timestampMs: (t += 1000),
    );
  });
}

const _ride = Ride(
  startedAtMs: 1700000000000,
  endedAtMs: 1700003600000,
  durationMs: 600000,
  distanceMeters: 6000,
  avgSpeedMps: 10,
  maxSpeedMps: 12,
  elevationGainMeters: 60,
);

void main() {
  test('samples cover the ride in order and match its distance', () {
    final s = hillSamples(_climb(601), totalDistanceM: 6300);
    expect(s, hasLength(120));
    for (var i = 1; i < s.length; i++) {
      expect(s[i].distanceM, greaterThan(s[i - 1].distanceM));
      expect(s[i].altitudeM, greaterThan(s[i - 1].altitudeM));
    }
    expect(s.last.distanceM, closeTo(6300, 60));
    // 5% more distance than the raw positions add up to, so 5% more speed.
    expect(s[60].speedMps, closeTo(10.5, 0.1));
  });

  test('a pause adds no riding time', () {
    final s = hillSamples(_climb(601, pauseAfter: 300), totalDistanceM: 6000);
    expect(s.last.elapsedMs, closeTo(600000, 6000));
    expect(s.every((e) => e.speedMps > 5), isTrue);
  });

  test('too few fixes or no distance gives no profile', () {
    expect(hillSamples(const [], totalDistanceM: 100), isEmpty);
    expect(hillSamples(_climb(1), totalDistanceM: 100), isEmpty);
    expect(hillSamples(_climb(50), totalDistanceM: 0), isEmpty);
  });

  testWidgets('touching the hills reads that point and marks the map', (tester) async {
    tester.view
      ..physicalSize = const Size(400, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakeRideRepository();
    final id = await repo.saveRide(_ride, _climb(601));
    final saved = (await repo.listRides()).single;
    expect(saved.id, id);
    await tester.pumpWidget(
      RepositoryProvider<RideRepository>.value(
        value: repo,
        child: BlocProvider(
          create: (_) => RideBloc(repository: repo),
          child: CupertinoApp(home: RideDetailScreen(ride: saved)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    RouteCanvas map() => tester.widget<RouteCanvas>(find.byType(RouteCanvas));
    expect(find.textContaining('Drag to explore'), findsOneWidget);
    expect(map().marker, isNull);

    final chart = find.descendant(
      of: find.byType(HillProfile),
      matching: find.byType(GestureDetector),
    );
    await tester.ensureVisible(chart);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(chart));
    await tester.pumpAndSettle();
    expect(find.text('36.0 km/h'), findsWidgets);
    expect(find.text('130 m'), findsOneWidget);
    expect(map().marker, isNotNull);
    await repo.dispose();
  });

  for (final format in ShareCardFormat.values) {
    for (final stats in [
      ShareStat.values.toSet(),
      {ShareStat.distance},
      {ShareStat.calories},
    ]) {
      testWidgets('${format.label} map card fits ${stats.length} stats', (tester) async {
        tester.view
          ..physicalSize = format.pixelSize
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          CupertinoApp(
            home: ShareCardWidget(
              ride: _ride,
              points: _climb(50),
              isMetric: true,
              format: format,
              stats: stats,
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        // Carved on the stone, not repeated in the list.
        final onStone = stats.contains(ShareStat.distance);
        expect(find.text('6.00'), onStone ? findsOneWidget : findsNothing);
        expect(find.text('Distance'), findsNothing);
      });
    }
  }
}
