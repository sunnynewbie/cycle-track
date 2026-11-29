import '../../domain/entities/ride.dart';

/// Generates standard GPX 1.1 XML from a ride and its GPS track points.
String buildGpxXml(Ride ride, List<TrackPoint> points) {
  final startIso = DateTime.fromMillisecondsSinceEpoch(ride.startedAtMs, isUtc: true)
      .toIso8601String();
  final buffer = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln('<gpx version="1.1" creator="Cycle Track" xmlns="http://www.topografix.com/GPX/1/1">')
    ..writeln('  <metadata>')
    ..writeln('    <time>$startIso</time>')
    ..writeln('  </metadata>')
    ..writeln('  <trk>')
    ..writeln('    <name>Cycle Track Ride</name>')
    ..writeln('    <trkseg>');

  for (final p in points) {
    final timeIso = DateTime.fromMillisecondsSinceEpoch(p.timestampMs, isUtc: true)
        .toIso8601String();
    buffer
      ..writeln('      <trkpt lat="${p.lat.toStringAsFixed(6)}" lon="${p.lon.toStringAsFixed(6)}">')
      ..writeln('        <ele>${p.altitude.toStringAsFixed(1)}</ele>')
      ..writeln('        <time>$timeIso</time>')
      ..writeln('      </trkpt>');
  }

  buffer
    ..writeln('    </trkseg>')
    ..writeln('  </trk>')
    ..writeln('</gpx>');
  return buffer.toString();
}
