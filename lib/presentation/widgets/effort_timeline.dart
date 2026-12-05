import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/utils/effort_math.dart';
import '../../core/utils/ride_math.dart';
import '../../core/utils/run_math.dart';
import '../../domain/entities/activity_type.dart';
import '../../domain/entities/ride.dart';
import 'glass_surface.dart';

/// Horizontal strip showing which parts of the ride were low/moderate/high
/// intensity effort over time. A separate widget from [RouteCanvas] — that
/// map already uses color for ride-progression and stroke-width for
/// revisits, so adding intensity there too would overload one canvas with
/// three unrelated encodings.
class EffortTimeline extends StatelessWidget {
  const EffortTimeline({
    super.key,
    required this.points,
    required this.riderWeightKg,
    this.activityType = ActivityType.cycling,
    this.height = 28,
    this.emptyLabel = 'Effort breakdown will appear once GPS moves',
  });

  final List<TrackPoint> points;
  final double riderWeightKg;
  final ActivityType activityType;
  final double height;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    final mutedText = CupertinoColors.secondaryLabel.resolveFrom(context);
    final segments = effortSegments(points, riderWeightKg, activityType: activityType);

    if (segments.isEmpty) {
      return GlassSurface(
        borderRadius: 16,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(CupertinoIcons.waveform_path, color: mutedText, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  emptyLabel,
                  style: TextStyle(color: mutedText, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final lowColor = CupertinoColors.systemTeal.resolveFrom(context);
    final moderateColor = CupertinoColors.systemOrange.resolveFrom(context);
    final highColor = CupertinoColors.systemRed.resolveFrom(context);

    var lowMs = 0.0;
    var moderateMs = 0.0;
    var highMs = 0.0;
    for (final s in segments) {
      switch (s.zone) {
        case EffortZone.low:
          lowMs += s.durationMs;
        case EffortZone.moderate:
          moderateMs += s.durationMs;
        case EffortZone.high:
          highMs += s.durationMs;
      }
    }

    String minutesLabel(double ms) => '${(ms / 60000).round()} min';
    final summary = '${minutesLabel(highMs)} high · '
        '${minutesLabel(moderateMs)} moderate · '
        '${minutesLabel(lowMs)} low';

    return Semantics(
      label: 'Effort over time: $summary',
      image: true,
      excludeSemantics: true,
      child: GlassSurface(
        borderRadius: 16,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: height,
                width: double.infinity,
                child: CustomPaint(
                  painter: _EffortPainter(
                    segments: segments,
                    lowColor: lowColor,
                    moderateColor: moderateColor,
                    highColor: highColor,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                summary,
                style: TextStyle(
                  fontSize: 12,
                  color: mutedText,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EffortSegment {
  const EffortSegment({required this.durationMs, required this.zone});
  final double durationMs;
  final EffortZone zone;
}

/// Derives a per-segment effort classification from consecutive track
/// points' speed/grade, using the ride's own average power as the baseline
/// (see [classifyEffort]). Pure function over already-available fields — no
/// extra state is tracked or persisted for this.
List<EffortSegment> effortSegments(
  List<TrackPoint> points,
  double riderWeightKg, {
  ActivityType activityType = ActivityType.cycling,
}) {
  if (points.length < 2) return const [];

  final isCycling = activityType == ActivityType.cycling;
  final durationsMs = <double>[];
  final powers = <double>[];
  for (var i = 1; i < points.length; i++) {
    final prev = points[i - 1];
    final cur = points[i];
    final dtSec = (cur.timestampMs - prev.timestampMs) / 1000.0;
    if (dtSec <= 0) continue;
    final segmentM = haversineMeters(prev.lat, prev.lon, cur.lat, cur.lon);
    final speedMps = segmentM / dtSec;
    // "powers" holds watts for cycling or a MET value for run/walk — both
    // feed the same ratio-based classifyEffort, which only cares that a
    // higher value means more intensity relative to the ride's own average.
    final intensity = isCycling
        ? estimatedPowerWatts(
            speedMps: speedMps,
            gradePercent:
                segmentM >= 1.0 ? (cur.altitude - prev.altitude) / segmentM * 100.0 : 0.0,
            riderMassKg: riderWeightKg,
          )
        : metFromSpeed(speedMps);
    durationsMs.add(dtSec * 1000.0);
    powers.add(intensity);
  }
  if (durationsMs.isEmpty) return const [];

  var totalDurationMs = 0.0;
  var weightedPower = 0.0;
  for (var i = 0; i < durationsMs.length; i++) {
    totalDurationMs += durationsMs[i];
    weightedPower += powers[i] * durationsMs[i];
  }
  final avgPowerWatts = totalDurationMs > 0 ? weightedPower / totalDurationMs : 0.0;

  return List.generate(
    durationsMs.length,
    (i) => EffortSegment(
      durationMs: durationsMs[i],
      zone: classifyEffort(powers[i], avgPowerWatts),
    ),
  );
}

class _EffortPainter extends CustomPainter {
  _EffortPainter({
    required this.segments,
    required this.lowColor,
    required this.moderateColor,
    required this.highColor,
  });

  final List<EffortSegment> segments;
  final Color lowColor;
  final Color moderateColor;
  final Color highColor;

  @override
  void paint(Canvas canvas, Size size) {
    final totalMs = segments.fold<double>(0.0, (sum, s) => sum + s.durationMs);
    if (totalMs <= 0) return;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(8),
    );
    canvas.save();
    canvas.clipRRect(rrect);

    var x = 0.0;
    for (final s in segments) {
      final w = (s.durationMs / totalMs) * size.width;
      final color = switch (s.zone) {
        EffortZone.low => lowColor,
        EffortZone.moderate => moderateColor,
        EffortZone.high => highColor,
      };
      canvas.drawRect(
        Rect.fromLTWH(x, 0, math.max(0.5, w), size.height),
        Paint()..color = color,
      );
      x += w;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EffortPainter oldDelegate) {
    return oldDelegate.segments != segments;
  }
}
