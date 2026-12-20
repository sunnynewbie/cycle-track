import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/utils/effort_math.dart';
import '../../core/utils/ride_math.dart';
import '../../core/utils/run_math.dart';
import '../../domain/entities/activity_type.dart';
import '../../domain/entities/ride.dart';
import '../theme/app_colors.dart';
import 'app_card.dart';

/// Effort over the ride: a line of effort relative to the ride's typical effort
/// (100% = average), with the Low/High zone boundaries marked, plus a
/// breakdown of time spent in each zone. Touch and drag the chart to read
/// any moment.
///
/// A separate widget from [RouteCanvas] — that map already uses color for
/// ride progression and stroke width for revisits.
class EffortTimeline extends StatefulWidget {
  const EffortTimeline({
    super.key,
    required this.points,
    required this.riderWeightKg,
    this.activityType = ActivityType.cycling,
    this.height = 120,
    this.emptyLabel = 'Effort breakdown will appear once GPS moves',
    this.showChart = true,
  });

  final List<TrackPoint> points;
  final double riderWeightKg;
  final ActivityType activityType;

  /// Height of the plot itself (axis labels and the breakdown come on top).
  final double height;
  final String emptyLabel;

  /// False leaves only the time spent in each zone, where another chart (the
  /// hill profile) already shows effort along the ride and shares its colors.
  final bool showChart;

  @override
  State<EffortTimeline> createState() => _EffortTimelineState();
}

/// One ridden stretch between two GPS fixes.
class EffortSegment {
  const EffortSegment({
    required this.durationMs,
    required this.zone,
    this.startMs = 0,
    this.ratio = 0,
  });

  final double durationMs;
  final EffortZone zone;

  /// Ridden time before this stretch began (pauses excluded).
  final double startMs;

  /// Effort as a fraction of the ride's average (1.0 = average).
  final double ratio;
}

/// A gap between fixes longer than this is a pause, not riding: it is left
/// out so a stop doesn't show up as a long stretch of "low" effort.
const _maxSegmentGapMs = 60 * 1000.0;

/// Derives a per-segment effort classification from consecutive track
/// points' speed/grade, using the ride's typical effort as the baseline (see
/// [classifyEffort]). Pure function over already-available fields.
List<EffortSegment> effortSegments(
  List<TrackPoint> points,
  double riderWeightKg, {
  ActivityType activityType = ActivityType.cycling,
}) {
  if (points.length < 2) return const [];

  final isCycling = activityType == ActivityType.cycling;
  final durationsMs = <double>[];
  final intensities = <double>[];
  for (var i = 1; i < points.length; i++) {
    final prev = points[i - 1];
    final cur = points[i];
    final dtMs = (cur.timestampMs - prev.timestampMs).toDouble();
    if (dtMs <= 0 || dtMs > _maxSegmentGapMs) continue;
    final dtSec = dtMs / 1000.0;
    final segmentM = haversineMeters(prev.lat, prev.lon, cur.lat, cur.lon);
    final speedMps = segmentM / dtSec;
    // Watts for cycling or a MET value for run/walk — both feed the same
    // ratio-based classifyEffort, which only needs "higher = harder".
    final intensity = isCycling
        ? estimatedPowerWatts(
            speedMps: speedMps,
            gradePercent: segmentM >= 1.0
                ? (cur.altitude - prev.altitude) / segmentM * 100.0
                : 0.0,
            riderMassKg: riderWeightKg,
          )
        : metFromSpeed(speedMps);
    durationsMs.add(dtMs);
    intensities.add(intensity);
  }
  if (durationsMs.isEmpty) return const [];

  // Baseline: the ride's typical effort (time-weighted median), not its
  // mean. A single GPS jump can imply a 100 km/h burst and enormous power;
  // with a mean baseline that one outlier would push the rest of the ride
  // into "low". The median ignores it.
  final baseline = _weightedMedian(intensities, durationsMs);

  var startMs = 0.0;
  return List.generate(durationsMs.length, (i) {
    final segment = EffortSegment(
      durationMs: durationsMs[i],
      zone: classifyEffort(intensities[i], baseline),
      startMs: startMs,
      ratio: baseline > 0 ? intensities[i] / baseline : 0.0,
    );
    startMs += durationsMs[i];
    return segment;
  });
}

/// The value below which half of the total [weights] lies. Falls back to the
/// weighted mean if the median is zero (a ride that was mostly coasting), so
/// the ratios stay meaningful.
double _weightedMedian(List<double> values, List<double> weights) {
  final order = List<int>.generate(values.length, (i) => i)
    ..sort((a, b) => values[a].compareTo(values[b]));
  final total = weights.fold<double>(0, (sum, w) => sum + w);
  var acc = 0.0;
  var median = 0.0;
  for (final i in order) {
    acc += weights[i];
    if (acc >= total / 2) {
      median = values[i];
      break;
    }
  }
  if (median > 0) return median;
  var weighted = 0.0;
  for (var i = 0; i < values.length; i++) {
    weighted += values[i] * weights[i];
  }
  return total > 0 ? weighted / total : 0.0;
}

/// A smoothed point on the effort line.
class EffortSample {
  const EffortSample({
    required this.midMs,
    required this.ratio,
    required this.zone,
  });

  /// Middle of the bucket, in ridden time.
  final double midMs;
  final double ratio;
  final EffortZone zone;
}

/// Averages [segments] into time buckets so the line shows the trend rather
/// than second-by-second GPS noise. Buckets are at least 10s long and there
/// are never more than [maxBuckets] of them.
List<EffortSample> smoothEffort(
  List<EffortSegment> segments, {
  int maxBuckets = 120,
}) {
  if (segments.isEmpty) return const [];
  final totalMs = segments.last.startMs + segments.last.durationMs;
  if (totalMs <= 0) return const [];
  final bucketMs = math.max(10000.0, totalMs / maxBuckets);
  final count = math.max(1, (totalMs / bucketMs).ceil());
  final sums = List<double>.filled(count, 0);
  final weights = List<double>.filled(count, 0);

  for (final s in segments) {
    // Split each segment across the buckets it overlaps.
    var from = s.startMs;
    final to = s.startMs + s.durationMs;
    while (from < to) {
      final b = math.min(count - 1, (from / bucketMs).floor());
      final bucketEnd = (b + 1) * bucketMs;
      final part = math.min(to, bucketEnd) - from;
      sums[b] += s.ratio * part;
      weights[b] += part;
      from += part <= 0 ? to - from : part;
    }
  }

  final samples = <EffortSample>[];
  for (var b = 0; b < count; b++) {
    if (weights[b] <= 0) continue;
    final ratio = sums[b] / weights[b];
    final end = math.min(totalMs, (b + 1) * bucketMs);
    samples.add(
      EffortSample(
        midMs: (b * bucketMs + end) / 2,
        ratio: ratio,
        zone: _zoneForRatio(ratio),
      ),
    );
  }
  return samples;
}

/// Same thresholds as [classifyEffort], applied to a ratio.
EffortZone _zoneForRatio(double ratio) {
  if (ratio < 0.7) return EffortZone.low;
  if (ratio > 1.3) return EffortZone.high;
  return EffortZone.moderate;
}

/// One-hue ramp (light = low, dark = high on a light surface; reversed on
/// dark so harder effort keeps the most contrast). Validated as an ordinal
/// ramp against both surfaces.
class EffortColors {
  const EffortColors(this.low, this.moderate, this.high);

  final Color low;
  final Color moderate;
  final Color high;

  static EffortColors of(BuildContext context) => AppColors.isDark(context)
      ? const EffortColors(
          Color(0xFF8F6C0C),
          Color(0xFFD6A20F),
          Color(0xFFFFE48C),
        )
      : const EffortColors(
          Color(0xFFBF8A00),
          Color(0xFF8A6000),
          Color(0xFF452F00),
        );

  Color forZone(EffortZone zone) => switch (zone) {
    EffortZone.low => low,
    EffortZone.moderate => moderate,
    EffortZone.high => high,
  };
}

String _zoneName(EffortZone zone) => switch (zone) {
  EffortZone.low => 'Low',
  EffortZone.moderate => 'Moderate',
  EffortZone.high => 'High',
};

/// Width kept clear right of the plot for the zone-boundary labels.
const _labelGutter = 40.0;

String _formatClock(double ms) =>
    RideUnits.formatDuration(Duration(milliseconds: ms.round()));

class _EffortTimelineState extends State<EffortTimeline> {
  /// Index into the samples of the moment the rider is touching, if any.
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final secondary = AppColors.secondaryLabel(context);
    final segments = effortSegments(
      widget.points,
      widget.riderWeightKg,
      activityType: widget.activityType,
    );

    if (segments.isEmpty) {
      return AppCard(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(CupertinoIcons.waveform_path, color: secondary, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.emptyLabel,
                  style: TextStyle(color: secondary, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final samples = smoothEffort(segments);
    final totalMs = segments.last.startMs + segments.last.durationMs;
    final zoneMs = {for (final z in EffortZone.values) z: 0.0};
    for (final s in segments) {
      zoneMs[s.zone] = zoneMs[s.zone]! + s.durationMs;
    }
    final colors = EffortColors.of(context);
    final label = AppColors.label(context);
    final selected = _selected != null && _selected! < samples.length
        ? samples[_selected!]
        : null;

    String share(EffortZone z) => '${(zoneMs[z]! / totalMs * 100).round()}%';
    final summary = [
      for (final z in EffortZone.values.reversed)
        '${_zoneName(z)} ${_formatClock(zoneMs[z]!)} (${share(z)})',
    ].join(', ');

    return Semantics(
      label:
          'Effort compared with your typical effort over ${_formatClock(totalMs)} '
          'of riding. $summary.',
      container: true,
      child: AppCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Effort',
                      style: TextStyle(
                        color: label,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        selected == null
                            ? '% of your typical effort'
                            : '${_formatClock(selected.midMs)} · '
                                  '${(selected.ratio * 100).round()}% · '
                                  '${_zoneName(selected.zone)}',
                        textAlign: TextAlign.right,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: selected == null ? secondary : label,
                          fontSize: 12,
                          fontWeight: selected == null
                              ? FontWeight.w400
                              : FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.showChart) ...[
                const SizedBox(height: 10),
                ExcludeSemantics(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth - _labelGutter;
                      void select(double dx) {
                        if (samples.isEmpty || width <= 0) return;
                        final t = (dx / width).clamp(0.0, 1.0) * totalMs;
                        var best = 0;
                        for (var i = 1; i < samples.length; i++) {
                          if ((samples[i].midMs - t).abs() <
                              (samples[best].midMs - t).abs()) {
                            best = i;
                          }
                        }
                        if (best != _selected) setState(() => _selected = best);
                      }

                      void clear() {
                        if (_selected != null) setState(() => _selected = null);
                      }

                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) => select(d.localPosition.dx),
                        onTapUp: (_) => clear(),
                        onHorizontalDragStart: (d) => select(d.localPosition.dx),
                        onHorizontalDragUpdate: (d) => select(d.localPosition.dx),
                        onHorizontalDragEnd: (_) => clear(),
                        onHorizontalDragCancel: clear,
                        child: SizedBox(
                          height: widget.height,
                          width: double.infinity,
                          child: CustomPaint(
                            painter: _EffortChartPainter(
                              samples: samples,
                              totalMs: totalMs,
                              colors: colors,
                              gridColor: AppColors.separator(context),
                              referenceColor: secondary,
                              surfaceColor: AppColors.surface(context),
                              selected: _selected,
                              textDirection: Directionality.of(context),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 4),
                ExcludeSemantics(
                  child: DefaultTextStyle(
                    style: TextStyle(
                      color: secondary,
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(right: _labelGutter),
                      child: Row(
                        children: [
                          Text(_formatClock(0)),
                          const Spacer(),
                          Text(_formatClock(totalMs / 2)),
                          const Spacer(),
                          Text(_formatClock(totalMs)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              ExcludeSemantics(
                child: Column(
                  children: [
                    for (final z in EffortZone.values.reversed)
                      _ZoneRow(
                        name: _zoneName(z),
                        hint: switch (z) {
                          EffortZone.high => 'above 130%',
                          EffortZone.moderate => '70–130%',
                          EffortZone.low => 'below 70%',
                        },
                        fraction: zoneMs[z]! / totalMs,
                        value: _formatClock(zoneMs[z]!),
                        color: colors.forZone(z),
                        trackColor: AppColors.surfaceRaised(context),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One row of the zone breakdown: swatch, name, share bar, minutes.
class _ZoneRow extends StatelessWidget {
  const _ZoneRow({
    required this.name,
    required this.hint,
    required this.fraction,
    required this.value,
    required this.color,
    required this.trackColor,
  });

  final String name;
  final String hint;
  final double fraction;
  final String value;
  final Color color;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    final label = AppColors.label(context);
    final secondary = AppColors.secondaryLabel(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 140,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: name,
                    style: TextStyle(
                      color: label,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  TextSpan(
                    text: '  $hint',
                    style: TextStyle(color: secondary, fontSize: 12),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => Stack(
                children: [
                  Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: trackColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  Container(
                    height: 8,
                    width: fraction <= 0
                        ? 0
                        : math.max(4, c.maxWidth * fraction),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 56,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: label,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EffortChartPainter extends CustomPainter {
  _EffortChartPainter({
    required this.samples,
    required this.totalMs,
    required this.colors,
    required this.gridColor,
    required this.referenceColor,
    required this.surfaceColor,
    required this.selected,
    required this.textDirection,
  });

  final List<EffortSample> samples;
  final double totalMs;
  final EffortColors colors;
  final Color gridColor;
  final Color referenceColor;
  final Color surfaceColor;
  final int? selected;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.isEmpty || totalMs <= 0) return;

    // Top of the scale: room for the peaks, but a single spike can't squash
    // the rest of the ride. Always shows the 130% line with some headroom.
    final sorted = samples.map((s) => s.ratio).toList()..sort();
    final p95 = sorted[((sorted.length - 1) * 0.95).round()];
    final yMax = (p95 * 1.15).clamp(1.6, 3.0);

    final plotW = size.width - _labelGutter;
    double x(double ms) => ms / totalMs * plotW;
    double y(double ratio) =>
        size.height - (ratio.clamp(0.0, yMax) / yMax) * size.height;

    // Baseline.
    canvas.drawLine(
      Offset(0, size.height - 0.5),
      Offset(plotW, size.height - 0.5),
      Paint()
        ..color = gridColor
        ..strokeWidth = 1,
    );

    // Zone boundaries: dashed reference lines across the plot, their
    // number in the gutter at the right end so it never sits on the line.
    for (final ratio in [1.3, 0.7]) {
      final ly = y(ratio);
      final dash = Paint()
        ..color = referenceColor.withValues(alpha: 0.7)
        ..strokeWidth = 1.5;
      for (var dx = 0.0; dx < plotW; dx += 10) {
        canvas.drawLine(
          Offset(dx, ly),
          Offset(math.min(dx + 6, plotW), ly),
          dash,
        );
      }
      final tp = TextPainter(
        text: TextSpan(
          text: '${(ratio * 100).round()}%',
          style: TextStyle(
            color: referenceColor,
            fontFamily: 'Overpass',
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: textDirection,
      )..layout();
      tp.paint(canvas, Offset(plotW + 6, ly - tp.height / 2));
    }

    final points = [for (final s in samples) Offset(x(s.midMs), y(s.ratio))];
    // A lone bucket still gets a visible stretch of line.
    if (points.length == 1) {
      points
        ..clear()
        ..addAll([
          Offset(0, y(samples.first.ratio)),
          Offset(plotW, y(samples.first.ratio)),
        ]);
    }

    // Soft wash under the line.
    final area = Path()..moveTo(points.first.dx, size.height);
    for (final p in points) {
      area.lineTo(p.dx, p.dy);
    }
    area
      ..lineTo(points.last.dx, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()..color = colors.moderate.withValues(alpha: 0.10),
    );

    // The line, each stretch colored by the zone it reaches.
    final line = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < points.length; i++) {
      final zone = samples.length == 1 ? samples.first.zone : samples[i].zone;
      line.color = colors.forZone(zone);
      canvas.drawLine(points[i - 1], points[i], line);
    }

    // Touch crosshair: hairline + dot with a surface ring.
    final sel = selected;
    if (sel != null && sel < samples.length) {
      final p = Offset(x(samples[sel].midMs), y(samples[sel].ratio));
      canvas.drawLine(
        Offset(p.dx, 0),
        Offset(p.dx, size.height),
        Paint()
          ..color = referenceColor
          ..strokeWidth = 1,
      );
      canvas.drawCircle(p, 6, Paint()..color = surfaceColor);
      canvas.drawCircle(
        p,
        4,
        Paint()..color = colors.forZone(samples[sel].zone),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EffortChartPainter old) =>
      old.samples != samples ||
      old.selected != selected ||
      old.totalMs != totalMs ||
      old.colors.high != colors.high ||
      old.gridColor != gridColor;
}
