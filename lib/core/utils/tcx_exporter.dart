import '../../domain/entities/activity_type.dart';
import '../../domain/entities/ride.dart';
import 'ride_math.dart';

/// Generates Garmin Training Center XML (TCX) from a ride and its GPS track
/// points. TCX carries lap-level summary stats (distance, calories, max
/// speed) and per-point heart rate that plain GPX does not, so it is offered
/// as an alternative export format rather than a replacement for GPX.
String buildTcxXml(Ride ride, List<TrackPoint> points) {
  final startIso =
      DateTime.fromMillisecondsSinceEpoch(ride.startedAtMs, isUtc: true).toIso8601String();
  // TCX's Sport attribute only defines Biking/Running/Other — walking has no
  // dedicated value, so run/walk rides are exported as Running (closer to
  // reality for most importing tools than the catch-all Other).
  final sport = ride.activityType == ActivityType.cycling ? 'Biking' : 'Running';

  final buffer = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
      '<TrainingCenterDatabase xmlns="http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2">',
    )
    ..writeln('  <Activities>')
    ..writeln('    <Activity Sport="$sport">')
    ..writeln('      <Id>$startIso</Id>')
    ..writeln('      <Lap StartTime="$startIso">')
    ..writeln('        <TotalTimeSeconds>${(ride.durationMs / 1000.0).toStringAsFixed(1)}</TotalTimeSeconds>')
    ..writeln('        <DistanceMeters>${ride.distanceMeters.toStringAsFixed(1)}</DistanceMeters>')
    ..writeln('        <MaximumSpeed>${ride.maxSpeedMps.toStringAsFixed(2)}</MaximumSpeed>')
    ..writeln('        <Calories>${ride.caloriesKcal.round()}</Calories>')
    ..writeln('        <Intensity>Active</Intensity>')
    ..writeln('        <TriggerMethod>Manual</TriggerMethod>')
    ..writeln('        <Track>');

  double cumulativeDistanceM = 0.0;
  TrackPoint? prev;
  for (final p in points) {
    if (prev != null) {
      cumulativeDistanceM += haversineMeters(prev.lat, prev.lon, p.lat, p.lon);
    }
    prev = p;

    final timeIso = DateTime.fromMillisecondsSinceEpoch(p.timestampMs, isUtc: true).toIso8601String();
    buffer
      ..writeln('          <Trackpoint>')
      ..writeln('            <Time>$timeIso</Time>')
      ..writeln('            <Position>')
      ..writeln('              <LatitudeDegrees>${p.lat.toStringAsFixed(6)}</LatitudeDegrees>')
      ..writeln('              <LongitudeDegrees>${p.lon.toStringAsFixed(6)}</LongitudeDegrees>')
      ..writeln('            </Position>')
      ..writeln('            <AltitudeMeters>${p.altitude.toStringAsFixed(1)}</AltitudeMeters>')
      ..writeln('            <DistanceMeters>${cumulativeDistanceM.toStringAsFixed(1)}</DistanceMeters>')
      ..writeln('          </Trackpoint>');
  }

  buffer
    ..writeln('        </Track>')
    ..writeln('      </Lap>')
    ..writeln('    </Activity>')
    ..writeln('  </Activities>')
    ..writeln('</TrainingCenterDatabase>');
  return buffer.toString();
}
