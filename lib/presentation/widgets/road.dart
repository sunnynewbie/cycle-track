import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/utils/ride_math.dart';
import '../../core/utils/ride_stats.dart';
import '../theme/app_colors.dart';
import 'app_text.dart';

/// The app's central picture: the rider's distance as one long road. It is a
/// still drawing everywhere; nothing here animates.

/// Distance from the right edge to the middle of the road where it enters the
/// Ride tab. [RoadStrip] and [WeekRoad] share it so the two pieces join up.
const _entryInset = 45.0;
const _roadWidth = 24.0;

void _drawDashes(Canvas canvas, Path path, Paint paint, double dash, double gap) {
  for (final metric in path.computeMetrics()) {
    for (var at = 0.0; at < metric.length; at += dash + gap) {
      canvas.drawPath(
        metric.extractPath(at, math.min(at + dash, metric.length)),
        paint,
      );
    }
  }
}

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width;

/// A straight piece of road running down the right-hand side of a header.
class RoadStrip extends StatelessWidget {
  const RoadStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _entryInset * 2,
      child: CustomPaint(
        painter: _StripPainter(
          AppColors.road(context),
          MediaQuery.paddingOf(context).top,
        ),
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  const _StripPainter(this.road, this.topInset);

  final Color road;

  /// The road starts below the status bar, whose icons need a plain ground.
  final double topInset;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width - _entryInset;
    // Half a pixel past the edge, so no seam shows where the road continues.
    final line = Path()
      ..moveTo(x, topInset)
      ..lineTo(x, size.height + 0.5);
    canvas.drawPath(line, _stroke(road, _roadWidth));
    _drawDashes(canvas, line, _stroke(AppColors.roadPaint, 3), 14, 12);
  }

  @override
  bool shouldRepaint(_StripPainter old) =>
      old.road != road || old.topInset != topInset;
}

/// This week's riding as a winding road with a stop for each day ridden,
/// ending at the bottom center, where the Start button continues it.
class WeekRoad extends StatelessWidget {
  const WeekRoad({super.key, required this.days, required this.isMetric});

  /// Days with at least one ride this week, oldest first.
  final List<DayDistance> days;
  final bool isMetric;

  static const _lead = 44.0;
  static const _tail = 30.0;

  @override
  Widget build(BuildContext context) {
    // Room for a label between two bends, growing with the text size.
    final stopHeight = 54 * MediaQuery.textScalerOf(context).scale(20) / 20;
    return CustomPaint(
      painter: _WeekRoadPainter(stops: days.length, road: AppColors.road(context)),
      child: days.isEmpty
          ? Container(
              constraints: const BoxConstraints(minHeight: 220),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.fromLTRB(24, 24, 150, 24),
              child: const AppText(
                'No rides yet this week. Your road starts here.',
                role: AppTextRole.sectionHeader,
              ),
            )
          : Padding(
              padding: const EdgeInsets.only(top: _lead, bottom: _tail),
              child: Column(
                children: [
                  for (final (i, day) in days.indexed)
                    Expanded(
                      child: Container(
                        constraints: BoxConstraints(minHeight: stopHeight),
                        alignment: i.isEven ? Alignment.centerLeft : Alignment.centerRight,
                        padding: const EdgeInsets.symmetric(horizontal: 92),
                        child: _StopLabel(day: day, isMetric: isMetric),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _StopLabel extends StatelessWidget {
  const _StopLabel({required this.day, required this.isMetric});

  final DayDistance day;
  final bool isMetric;

  static const _names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final name = day.isToday ? 'Today' : _names[day.day.weekday - 1];
    final distance = '${RideUnits.distanceValue(day.meters, isMetric: isMetric)} '
        '${RideUnits.distanceUnit(isMetric: isMetric)}';
    return Semantics(
      label: '$name: $distance',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          children: [
            AppText(name, role: AppTextRole.statLabel),
            const SizedBox(width: 6),
            AppText(distance, role: AppTextRole.stopValue),
          ],
        ),
      ),
    );
  }
}

class _WeekRoadPainter extends CustomPainter {
  const _WeekRoadPainter({required this.stops, required this.road});

  final int stops;
  final Color road;

  @override
  void paint(Canvas canvas, Size size) {
    final end = Offset(size.width / 2, size.height + 0.5);
    final spacing =
        stops == 0 ? 0.0 : (size.height - WeekRoad._lead - WeekRoad._tail) / stops;
    final points = [
      for (var i = 0; i < stops; i++)
        Offset(i.isEven ? 60 : size.width - 60, WeekRoad._lead + spacing * (i + 0.5)),
    ];

    /// Leaves and arrives heading straight down, so the pieces join smoothly.
    void bend(Path path, Offset from, Offset to) {
      final pull = (to.dy - from.dy) * 0.82;
      path.cubicTo(from.dx, from.dy + pull, to.dx, to.dy - pull, to.dx, to.dy);
    }

    // Runs straight for a moment first, so it joins the strip above cleanly.
    final entry = Offset(size.width - _entryInset, 14);
    final before = Path()
      ..moveTo(entry.dx, 0)
      ..lineTo(entry.dx, entry.dy);
    bend(before, entry, points.isEmpty ? end : points.first);

    final ridden = Path();
    if (points.isNotEmpty) {
      ridden.moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i <= points.length; i++) {
        bend(ridden, points[i - 1], i == points.length ? end : points[i]);
      }
    }

    const width = _roadWidth;
    final whole = Path()
      ..addPath(before, Offset.zero)
      ..addPath(ridden, Offset.zero);
    canvas.drawPath(whole, _stroke(road, width));
    _drawDashes(canvas, before, _stroke(AppColors.roadPaint, 3), 14, 12);
    canvas.drawPath(ridden, _stroke(AppColors.roadYellow, width * 0.32));
    for (final p in points) {
      canvas.drawCircle(p, width * 0.44, Paint()..color = road);
      canvas.drawCircle(p, width * 0.32, Paint()..color = AppColors.roadPaint);
    }
  }

  @override
  bool shouldRepaint(_WeekRoadPainter old) => old.stops != stops || old.road != road;
}

/// The kilometer (or mile) being ridden now: a fixed strip of road between
/// two numbered stones, filled with yellow paint as it is completed.
class KilometerRoad extends StatelessWidget {
  const KilometerRoad({super.key, required this.meters, required this.isMetric});

  final double meters;
  final bool isMetric;

  @override
  Widget build(BuildContext context) {
    final units = meters / (isMetric ? 1000.0 : 1609.344);
    final done = units.floor();
    final fraction = units - done;
    return Semantics(
      label: '${isMetric ? 'Kilometer' : 'Mile'} ${done + 1}, '
          '${(fraction * 100).floor()} percent done',
      child: CustomPaint(
        size: Size.infinite,
        painter: _KilometerPainter(
          done: done,
          // Whole percents are plenty, and save repainting on every fix.
          percent: (fraction * 100).floor(),
          topInset: MediaQuery.paddingOf(context).top,
          textScale: MediaQuery.textScalerOf(context).scale(1),
          road: AppColors.road(context),
          textDirection: Directionality.of(context),
        ),
      ),
    );
  }
}

class _KilometerPainter extends CustomPainter {
  const _KilometerPainter({
    required this.done,
    required this.percent,
    required this.topInset,
    required this.textScale,
    required this.road,
    required this.textDirection,
  });

  final int done;
  final int percent;
  final double topInset;
  final double textScale;
  final Color road;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Rect.fromLTRB(16, topInset, 76, size.height), Paint()..color = road);

    final top = topInset + 62;
    final bottom = size.height - 26;
    final y = bottom - (bottom - top) * percent / 100;
    if (y > topInset + 16) {
      _drawDashes(
        canvas,
        Path()
          ..moveTo(46, topInset + 4)
          ..lineTo(46, y - 12),
        _stroke(AppColors.roadPaint, 4),
        26,
        20,
      );
    }
    canvas.drawRect(
      Rect.fromLTRB(38, y, 54, size.height),
      Paint()..color = AppColors.roadYellow,
    );
    canvas.drawRect(
      Rect.fromLTWH(22, y - 3, 48, 6),
      Paint()..color = AppColors.roadPaint,
    );

    _stone(canvas, Offset(90, top), done + 1);
    // On a short screen the stats reach down here, so leave the stone out.
    if (size.height > 560 * textScale) _stone(canvas, Offset(90, bottom), done);
  }

  /// A roadside distance stone standing on [base] (its bottom-left corner).
  void _stone(Canvas canvas, Offset base, int number) {
    final rect = Rect.fromLTWH(base.dx, base.dy - 46, 46, 46);
    final shape = RRect.fromRectAndCorners(
      rect,
      topLeft: const Radius.elliptical(23, 18),
      topRight: const Radius.elliptical(23, 18),
    );
    canvas
      ..drawRRect(shape, Paint()..color = AppColors.roadPaint)
      ..save()
      ..clipRRect(shape)
      ..drawRect(
        Rect.fromLTWH(rect.left, rect.top, rect.width, 18),
        Paint()..color = AppColors.roadYellow,
      )
      ..restore()
      ..drawRRect(shape, _stroke(road, 2));
    final text = TextPainter(
      text: TextSpan(
        text: '$number',
        style: TextStyle(
          color: AppColors.onAccent,
          fontFamily: 'Overpass',
          fontSize: number > 99 ? 16 : 20,
          fontWeight: FontWeight.w900,
          height: 1,
        ),
      ),
      textDirection: textDirection,
    )..layout();
    text.paint(
      canvas,
      Offset(rect.center.dx - text.width / 2, rect.top + 33 - text.height / 2),
    );
  }

  @override
  bool shouldRepaint(_KilometerPainter old) =>
      old.done != done ||
      old.percent != percent ||
      old.topInset != topInset ||
      old.textScale != textScale ||
      old.road != road;
}

/// One saved ride's piece of road in History. Yellow marks this week.
class RoadPiece extends StatelessWidget {
  const RoadPiece({super.key, required this.isThisWeek});

  final bool isThisWeek;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      child: CustomPaint(
        painter: _PiecePainter(
          isThisWeek: isThisWeek,
          road: AppColors.road(context),
        ),
      ),
    );
  }
}

class _PiecePainter extends CustomPainter {
  const _PiecePainter({required this.isThisWeek, required this.road});

  final bool isThisWeek;
  final Color road;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = road);
    final x = size.width / 2;
    if (isThisWeek) {
      canvas.drawRect(
        Rect.fromLTRB(x - 4, 8, x + 4, size.height - 8),
        Paint()..color = AppColors.roadYellow,
      );
    } else {
      final line = Path()
        ..moveTo(x, 8)
        ..lineTo(x, size.height - 8);
      _drawDashes(canvas, line, _stroke(AppColors.roadPaint, 3), 12, 9);
    }
  }

  @override
  bool shouldRepaint(_PiecePainter old) =>
      old.isThisWeek != isThisWeek || old.road != road;
}
