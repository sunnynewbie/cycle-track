import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/utils/effort_math.dart';
import '../../core/utils/hill_samples.dart';
import '../../core/utils/ride_math.dart';
import '../theme/app_colors.dart';
import 'app_card.dart';
import 'app_text.dart';
import 'effort_timeline.dart';

/// The ride seen from the side: its hills over distance, each stretch colored
/// by how hard it was. Touch or drag to read speed, height and time at any
/// point; the reading stays until another point is touched.
class HillProfile extends StatelessWidget {
  const HillProfile({
    super.key,
    required this.samples,
    required this.effort,
    required this.totalDistanceM,
    required this.isMetric,
    required this.selected,
    required this.onSelect,
  });

  final List<HillSample> samples;

  /// The same smoothed effort the zone breakdown is based on.
  final List<EffortSample> effort;
  final double totalDistanceM;
  final bool isMetric;

  /// Index into [samples], held by the screen so the map can mark it too.
  final int? selected;
  final ValueChanged<int> onSelect;

  EffortZone _zoneAt(double elapsedMs) {
    if (effort.isEmpty) return EffortZone.moderate;
    return effort
        .reduce(
          (a, b) =>
              (a.midMs - elapsedMs).abs() <= (b.midMs - elapsedMs).abs() ? a : b,
        )
        .zone;
  }

  String _height(double m) =>
      '${RideUnits.elevationValue(m, isMetric: isMetric)} '
      '${RideUnits.elevationUnit(isMetric: isMetric)}';

  String _distance(double m) =>
      '${RideUnits.distanceValue(m, isMetric: isMetric)} '
      '${RideUnits.distanceUnit(isMetric: isMetric)}';

  String _speed(double mps) =>
      '${RideUnits.speedValue(mps, isMetric: isMetric)} '
      '${RideUnits.speedUnit(isMetric: isMetric)}';

  String _time(double ms) =>
      RideUnits.formatDuration(Duration(milliseconds: ms.round()));

  @override
  Widget build(BuildContext context) {
    if (samples.length < 2) return const SizedBox.shrink();

    final heights = samples.map((s) => s.altitudeM);
    final low = heights.reduce(math.min);
    final high = heights.reduce(math.max);
    final index = selected;
    final at = index != null && index < samples.length ? samples[index] : null;
    final reading = at == null
        ? 'From ${_height(low)} to ${_height(high)}'
        : '${_distance(at.distanceM)}, ${_speed(at.speedMps)}, '
            '${_height(at.altitudeM)}, ${_time(at.elapsedMs)}';

    void step(int by) {
      final from = index ?? (by > 0 ? -1 : samples.length);
      onSelect((from + by).clamp(0, samples.length - 1));
    }

    return Semantics(
      container: true,
      label: 'Hills along the ride',
      value: reading,
      increasedValue: 'Further along',
      decreasedValue: 'Further back',
      // A tenth of the ride per swipe.
      onIncrease: () => step(math.max(1, samples.length ~/ 10)),
      onDecrease: () => step(-math.max(1, samples.length ~/ 10)),
      excludeSemantics: true,
      child: AppCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppText('Hills', role: AppTextRole.heading),
            const SizedBox(height: 6),
            if (at == null)
              AppText('$reading. Drag to explore.', role: AppTextRole.caption)
            else
              Wrap(
                spacing: 16,
                children: [
                  for (final value in [
                    _distance(at.distanceM),
                    _speed(at.speedMps),
                    _height(at.altitudeM),
                    _time(at.elapsedMs),
                  ])
                    AppText(
                      value,
                      role: AppTextRole.caption,
                      color: AppColors.label(context),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, box) {
                void select(double dx) {
                  final meters = dx / box.maxWidth * totalDistanceM;
                  var best = 0;
                  for (var i = 1; i < samples.length; i++) {
                    if ((samples[i].distanceM - meters).abs() <
                        (samples[best].distanceM - meters).abs()) {
                      best = i;
                    }
                  }
                  if (best != index) onSelect(best);
                }

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => select(d.localPosition.dx),
                  onHorizontalDragStart: (d) => select(d.localPosition.dx),
                  onHorizontalDragUpdate: (d) => select(d.localPosition.dx),
                  child: CustomPaint(
                    size: Size(box.maxWidth, 130),
                    painter: _HillPainter(
                      samples: samples,
                      colors: [
                        for (final s in samples)
                          EffortColors.of(context).forZone(_zoneAt(s.elapsedMs)),
                      ],
                      totalDistanceM: totalDistanceM,
                      low: low,
                      high: high,
                      selected: index,
                      ink: AppColors.label(context),
                      surface: AppColors.surface(context),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final share in const [0.0, 0.5, 1.0])
                  Flexible(
                    child: AppText(
                      _distance(totalDistanceM * share),
                      role: AppTextRole.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HillPainter extends CustomPainter {
  const _HillPainter({
    required this.samples,
    required this.colors,
    required this.totalDistanceM,
    required this.low,
    required this.high,
    required this.selected,
    required this.ink,
    required this.surface,
  });

  final List<HillSample> samples;
  final List<Color> colors;
  final double totalDistanceM;
  final double low;
  final double high;
  final int? selected;
  final Color ink;
  final Color surface;

  /// Never stretch less than this to full height, or GPS wobble on a flat
  /// ride would look like mountains.
  static const _minSpanM = 40.0;

  @override
  void paint(Canvas canvas, Size size) {
    final span = math.max(_minSpanM, high - low);
    const top = 8.0;
    // The lowest point still has some ground under it.
    final floor = size.height * 0.82;
    double y(double altitude) => floor - (altitude - low) / span * (floor - top);

    // Reach both edges, although samples sit in the middle of their stretch.
    final line = [
      for (final s in samples)
        Offset(s.distanceM / totalDistanceM * size.width, y(s.altitudeM)),
    ];
    line.first = Offset(0, line.first.dy);
    line.last = Offset(size.width, line.last.dy);

    for (var i = 1; i < line.length; i++) {
      final a = line[i - 1];
      final b = line[i];
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, size.height)
          ..lineTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(b.dx, size.height)
          ..close(),
        Paint()
          ..color = colors[i]
          // Neighbors share an edge; smoothing it would leave a hairline.
          ..isAntiAlias = false,
      );
    }
    final ridge = Path()..moveTo(line.first.dx, line.first.dy);
    for (final p in line.skip(1)) {
      ridge.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      ridge,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );

    final at = selected;
    if (at == null || at >= line.length) return;
    final p = line[at];
    canvas
      ..drawLine(
        Offset(p.dx, 0),
        Offset(p.dx, size.height),
        Paint()
          ..color = surface
          ..strokeWidth = 5,
      )
      ..drawLine(
        Offset(p.dx, 0),
        Offset(p.dx, size.height),
        Paint()
          ..color = ink
          ..strokeWidth = 2,
      )
      ..drawCircle(p, 8, Paint()..color = surface)
      ..drawCircle(p, 6, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_HillPainter old) =>
      old.samples != samples ||
      old.selected != selected ||
      old.ink != ink ||
      old.surface != surface;
}
