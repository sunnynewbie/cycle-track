import '../../domain/entities/ride.dart';

/// Aggregate stats derived from the full ride history — pure function over
/// already-persisted [Ride] rows, no new schema or accumulation needed.
class RideStats {
  const RideStats({
    required this.weekDistanceMeters,
    required this.weekDuration,
    required this.monthDistanceMeters,
    required this.monthDuration,
    required this.currentStreakDays,
    required this.longestStreakDays,
  });

  final double weekDistanceMeters;
  final Duration weekDuration;
  final double monthDistanceMeters;
  final Duration monthDuration;

  /// Consecutive calendar days with at least one ride, counted backward from
  /// today. A ride yesterday (but none yet today) still counts as an active
  /// streak — the day isn't over — but two+ missed days resets it to 0.
  final int currentStreakDays;
  final int longestStreakDays;
}

DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

RideStats computeRideStats(List<Ride> rides, {DateTime? now}) {
  final today = _dateOnly(now ?? DateTime.now());
  final weekStart = startOfWeek(today);
  final monthStart = DateTime(today.year, today.month, 1);

  var weekDistance = 0.0;
  var weekDurationMs = 0;
  var monthDistance = 0.0;
  var monthDurationMs = 0;
  final rideDays = <DateTime>{};

  for (final ride in rides) {
    final startedAt = DateTime.fromMillisecondsSinceEpoch(ride.startedAtMs);
    rideDays.add(_dateOnly(startedAt));

    if (!startedAt.isBefore(weekStart)) {
      weekDistance += ride.distanceMeters;
      weekDurationMs += ride.durationMs;
    }
    if (!startedAt.isBefore(monthStart)) {
      monthDistance += ride.distanceMeters;
      monthDurationMs += ride.durationMs;
    }
  }

  var currentStreak = 0;
  if (rideDays.isNotEmpty) {
    var cursor = rideDays.contains(today) ? today : today.subtract(const Duration(days: 1));
    while (rideDays.contains(cursor)) {
      currentStreak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
  }

  var longestStreak = 0;
  if (rideDays.isNotEmpty) {
    final sortedDays = rideDays.toList()..sort();
    var run = 1;
    longestStreak = 1;
    for (var i = 1; i < sortedDays.length; i++) {
      final gapDays = sortedDays[i].difference(sortedDays[i - 1]).inDays;
      run = gapDays == 1 ? run + 1 : 1;
      if (run > longestStreak) longestStreak = run;
    }
  }

  return RideStats(
    weekDistanceMeters: weekDistance,
    weekDuration: Duration(milliseconds: weekDurationMs),
    monthDistanceMeters: monthDistance,
    monthDuration: Duration(milliseconds: monthDurationMs),
    currentStreakDays: currentStreak,
    longestStreakDays: longestStreak,
  );
}

/// The distance covered on one calendar day.
typedef DayDistance = ({DateTime day, double meters, bool isToday});

/// Every day of the current week (from Monday) with a ride, oldest first.
List<DayDistance> weekDays(List<Ride> rides, {DateTime? now}) {
  final today = _dateOnly(now ?? DateTime.now());
  final weekStart = startOfWeek(today);
  final meters = <DateTime, double>{};
  for (final ride in rides) {
    final day = _dateOnly(DateTime.fromMillisecondsSinceEpoch(ride.startedAtMs));
    if (day.isBefore(weekStart)) continue;
    meters[day] = (meters[day] ?? 0) + ride.distanceMeters;
  }
  return [
    for (final day in meters.keys.toList()..sort())
      (day: day, meters: meters[day]!, isToday: day == today),
  ];
}

/// Midnight on the Monday of [now]'s week.
DateTime startOfWeek(DateTime now) =>
    DateTime(now.year, now.month, now.day - (now.weekday - 1));

/// Whole days without a ride between two rides, 0 if on the same or
/// neighboring days. Counted in calendar days, so clock changes don't matter.
int restDaysBetween(int earlierMs, int laterMs) {
  DateTime utcDay(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return DateTime.utc(d.year, d.month, d.day);
  }

  final days = utcDay(laterMs).difference(utcDay(earlierMs)).inDays - 1;
  return days < 0 ? 0 : days;
}
