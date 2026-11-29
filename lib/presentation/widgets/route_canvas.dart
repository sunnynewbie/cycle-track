import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../domain/entities/ride.dart';
import 'glass_surface.dart';

/// Lightweight CustomPainter inside a Liquid Glass card for GPS route display.
class RouteCanvas extends StatelessWidget {
  const RouteCanvas({
    super.key,
    required this.points,
    this.height = 170,
    this.emptyLabel = 'Route trace will appear once GPS moves',
  });

  final List<TrackPoint> points;
  final double height;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    final mutedText = CupertinoColors.secondaryLabel.resolveFrom(context);
    final lineColor = CupertinoColors.systemBlue.resolveFrom(context);
    final semanticLabel = points.length < 2
        ? emptyLabel
        : 'GPS route map with ${points.length} recorded points';

    return Semantics(
      label: semanticLabel,
      image: true,
      excludeSemantics: true,
      child: GlassSurface(
        borderRadius: 22,
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: points.length < 2
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(CupertinoIcons.location, color: mutedText, size: 28),
                      const SizedBox(height: 8),
                      Text(
                        emptyLabel,
                        style: TextStyle(color: mutedText, fontSize: 13),
                      ),
                    ],
                  ),
                )
              : CustomPaint(
                  painter: _RoutePainter(points: points, lineColor: lineColor),
                  child: const SizedBox.expand(),
                ),
        ),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter({required this.points, required this.lineColor});

  final List<TrackPoint> points;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    double minLat = points.first.lat;
    double maxLat = points.first.lat;
    double minLon = points.first.lon;
    double maxLon = points.first.lon;

    for (final p in points) {
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lon < minLon) minLon = p.lon;
      if (p.lon > maxLon) maxLon = p.lon;
    }

    const padding = 20.0;
    final drawW = math.max(1.0, size.width - padding * 2);
    final drawH = math.max(1.0, size.height - padding * 2);

    final latSpan = math.max(1e-5, maxLat - minLat);
    final lonSpan = math.max(1e-5, maxLon - minLon);
    final scale = math.min(drawW / lonSpan, drawH / latSpan);

    final xOffset = padding + (drawW - lonSpan * scale) / 2;
    final yOffset = padding + (drawH - latSpan * scale) / 2;

    Offset project(TrackPoint p) {
      final x = xOffset + (p.lon - minLon) * scale;
      final y = yOffset + (maxLat - p.lat) * scale;
      return Offset(x, y);
    }

    final path = Path();
    final first = project(points.first);
    path.moveTo(first.dx, first.dy);
    // Cap rendered segments on multi-hour rides so paint stays O(1) bounded.
    final step = points.length > 400 ? (points.length / 400).ceil() : 1;
    for (var i = step; i < points.length - 1; i += step) {
      final pt = project(points[i]);
      path.lineTo(pt.dx, pt.dy);
    }
    final last = project(points.last);
    path.lineTo(last.dx, last.dy);

    final strokePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, strokePaint);

    canvas.drawCircle(first, 5.5, Paint()..color = CupertinoColors.systemGreen);
    canvas.drawCircle(last, 6.0, Paint()..color = CupertinoColors.systemRed);
    canvas.drawCircle(
      last,
      6.0,
      Paint()
        ..color = CupertinoColors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _RoutePainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.lineColor != lineColor;
  }
}
