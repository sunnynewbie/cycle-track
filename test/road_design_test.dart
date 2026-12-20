// The road design: which days the week's road shows, rest-day gaps, and what
// the recording screen keeps one tap away.
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:cycle_track/core/utils/ride_stats.dart';
import 'package:cycle_track/domain/entities/ride.dart';
import 'package:cycle_track/main.dart';
import 'package:cycle_track/presentation/widgets/ride_row.dart';
import 'package:cycle_track/presentation/widgets/road.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_ride_repository.dart';

Ride _rideOn(DateTime day, {double meters = 5000}) => Ride(
      startedAtMs: day.millisecondsSinceEpoch,
      endedAtMs: day.millisecondsSinceEpoch + 1200000,
      durationMs: 1200000,
      distanceMeters: meters,
      avgSpeedMps: 4,
      maxSpeedMps: 8,
      elevationGainMeters: 10,
    );

void main() {
  test('weekDays adds up each day of this week, oldest first', () {
    final days = weekDays([
      _rideOn(DateTime(2024, 1, 10, 18), meters: 2000),
      _rideOn(DateTime(2024, 1, 10, 7), meters: 1000),
      _rideOn(DateTime(2024, 1, 8, 9), meters: 4000),
      _rideOn(DateTime(2024, 1, 7, 9), meters: 9000), // Last week.
    ], now: DateTime(2024, 1, 10, 20));
    expect(days.map((d) => d.meters), [4000, 3000]);
    expect(days.map((d) => d.isToday), [false, true]);
  });

  test('restDaysBetween counts only whole days without a ride', () {
    int rest(DateTime a, DateTime b) =>
        restDaysBetween(a.millisecondsSinceEpoch, b.millisecondsSinceEpoch);
    expect(rest(DateTime(2024, 1, 8, 7), DateTime(2024, 1, 8, 19)), 0);
    expect(rest(DateTime(2024, 1, 8, 23), DateTime(2024, 1, 9, 1)), 0);
    expect(rest(DateTime(2024, 1, 8, 23), DateTime(2024, 1, 12, 1)), 3);
  });

  test('formatRideDay is relative for recent days', () {
    final now = DateTime(2024, 1, 10, 1);
    expect(formatRideDay(DateTime(2024, 1, 10), now), 'Today');
    expect(formatRideDay(DateTime(2024, 1, 9, 23), now), 'Yesterday');
    expect(formatRideDay(DateTime(2024, 1, 6), now), 'Sat, Jan 6');
    expect(formatRideDay(DateTime(2023, 12, 30), now), 'Dec 30, 2023');
  });

  for (final count in [0, 1, 7]) {
    testWidgets('the week road fits $count days at 2x text', (tester) async {
      final days = [
        for (var i = 0; i < count; i++)
          (day: DateTime(2024, 1, 8 + i), meters: 12345.0, isToday: i == 6),
      ];
      await tester.pumpWidget(
        CupertinoApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Center(
              child: SizedBox(
                width: 360,
                height: 1200,
                child: WeekRoad(days: days, isMetric: true),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.textContaining('12.35 km', skipOffstage: false), findsNWidgets(count));
    });
  }

  testWidgets('all stats open over a ride and close again, buttons stay', (tester) async {
    final repo = FakeRideRepository();
    await tester.pumpWidget(CycleTrackApp(repository: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start Ride'));
    await tester.pumpAndSettle();
    expect(find.text('History'), findsNothing);

    await tester.ensureVisible(find.text('Show all stats'));
    await tester.tap(find.text('Show all stats'));
    await tester.pumpAndSettle();
    expect(find.text('Max speed'), findsOneWidget);
    expect(find.text('Pause').hitTestable(), findsOneWidget);

    await tester.tap(find.byIcon(CupertinoIcons.chevron_back));
    await tester.pumpAndSettle();
    expect(find.text('Max speed'), findsNothing);

    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('History'), findsOneWidget);
    await repo.dispose();
  });
}
