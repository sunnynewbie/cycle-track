import '../../domain/entities/activity_type.dart';
import 'ride_math.dart';

const _metersPerMile = 1609.344;

/// How many whole kilometers (or miles) fit in [meters].
int wholeUnits(double meters, {required bool isMetric}) =>
    (meters / (isMetric ? 1000.0 : _metersPerMile)).floor();

String _plural(int count, String word) => '$count $word${count == 1 ? '' : 's'}';

/// "1 hour 9 minutes", "5 minutes 3 seconds": seconds are left out once a
/// ride passes an hour, where they only make the sentence longer.
String spokenDuration(Duration duration) {
  final h = duration.inHours;
  final m = duration.inMinutes % 60;
  final s = duration.inSeconds % 60;
  return [
    if (h > 0) _plural(h, 'hour'),
    if (m > 0) _plural(m, 'minute'),
    if (h == 0 && (s > 0 || m == 0)) _plural(s, 'second'),
  ].join(' ');
}

String _spokenSpeed(double metersPerSecond, bool isMetric) =>
    '${RideUnits.speedValue(metersPerSecond, isMetric: isMetric)} '
    '${isMetric ? 'kilometers' : 'miles'} per hour';

/// Spoken each time a whole kilometer or mile is completed.
String distanceAnnouncement({
  required int units,
  required Duration elapsed,
  required double avgSpeedMps,
  required bool isMetric,
}) =>
    '${_plural(units, isMetric ? 'kilometer' : 'mile')}. '
    'Time, ${spokenDuration(elapsed)}. '
    'Average speed, ${_spokenSpeed(avgSpeedMps, isMetric)}.';

String _activityName(ActivityType type) => switch (type) {
  ActivityType.cycling => 'Ride',
  ActivityType.runWalk => 'Workout',
};

enum RideMoment { started, paused, autoPaused, resumed, discarded, saveFailed }

String momentAnnouncement(RideMoment moment, ActivityType type) {
  final name = _activityName(type);
  return switch (moment) {
    RideMoment.started => '$name started.',
    RideMoment.paused => '$name paused.',
    RideMoment.autoPaused => 'Auto-paused.',
    RideMoment.resumed => '$name resumed.',
    RideMoment.discarded => '$name discarded.',
    RideMoment.saveFailed => '$name ended, but it could not be saved.',
  };
}

/// Spoken once the ride has been saved.
String finishedAnnouncement({
  required ActivityType type,
  required double distanceMeters,
  required Duration duration,
  required double avgSpeedMps,
  required bool isMetric,
}) {
  final distance = RideUnits.distanceValue(distanceMeters, isMetric: isMetric);
  return '${_activityName(type)} finished. '
      '$distance ${isMetric ? 'kilometers' : 'miles'} '
      'in ${spokenDuration(duration)}. '
      'Average speed, ${_spokenSpeed(avgSpeedMps, isMetric)}.';
}
