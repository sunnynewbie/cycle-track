import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../domain/entities/ride.dart';
import '../theme/app_colors.dart';
import 'app_card.dart';

/// Lightweight CustomPainter inside a card for GPS route display.
class RouteCanvas extends StatelessWidget {
  const RouteCanvas({
    super.key,
    required this.points,
    this.height = 170,
    this.emptyLabel = 'Route trace will appear once GPS moves',
    this.marker,
  });

  final List<TrackPoint> points;
  final double height;
  final String emptyLabel;

  /// A moment of the ride to point out on the map.
  final TrackPoint? marker;

  @override
  Widget build(BuildContext context) {
    final mutedText = AppColors.secondaryLabel(context);
    final startColor = AppColors.routeStart(context);
    final endColor = AppColors.routeEnd(context);
    final revisitGrid = RouteRevisitGrid(points);
    final semanticLabel = points.length < 2
        ? emptyLabel
        : 'GPS route map with ${points.length} recorded points'
            '${revisitGrid.hasAnyRevisit ? ', with some sections ridden more than once' : ''}';

    return Semantics(
      label: semanticLabel,
      image: true,
      excludeSemantics: true,
      child: AppCard(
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
                        style: TextStyle(color: mutedText, fontSize: 14),
                      ),
                    ],
                  ),
                )
              : CustomPaint(
                  painter: RoutePainter(
                    points: points,
                    startColor: startColor,
                    endColor: endColor,
                    revisitGrid: revisitGrid,
                    marker: marker,
                    markerColor: AppColors.label(context),
                    markerRing: AppColors.surface(context),
                  ),
                  child: const SizedBox.expand(),
                ),
        ),
      ),
    );
  }
}

/// Buckets the full (unsampled) route into a coarse lat/lon grid and counts
/// fixes per cell, so a repeated lap or an out-and-back can be told apart
/// from a single pass over the same ground — a flat single-color line can't
/// show that on its own.
class RouteRevisitGrid {
  RouteRevisitGrid(List<TrackPoint> points) {
    if (points.length < 2) return;
    var minLat = points.first.lat;
    var maxLat = points.first.lat;
    var minLon = points.first.lon;
    var maxLon = points.first.lon;
    for (final p in points) {
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lon < minLon) minLon = p.lon;
      if (p.lon > maxLon) maxLon = p.lon;
    }
    _minLat = minLat;
    _minLon = minLon;
    _cellLat = math.max(1e-7, (maxLat - minLat) / 60.0);
    _cellLon = math.max(1e-7, (maxLon - minLon) / 60.0);
    for (final p in points) {
      final key = _keyFor(p.lat, p.lon);
      _counts[key] = (_counts[key] ?? 0) + 1;
    }
  }

  double _minLat = 0.0;
  double _minLon = 0.0;
  double _cellLat = 1.0;
  double _cellLon = 1.0;
  final Map<int, int> _counts = {};

  int _keyFor(double lat, double lon) {
    final row = ((lat - _minLat) / _cellLat).floor();
    final col = ((lon - _minLon) / _cellLon).floor();
    return row * 100003 + col;
  }

  bool isRevisited(TrackPoint p) => (_counts[_keyFor(p.lat, p.lon)] ?? 0) > 1;

  bool get hasAnyRevisit => _counts.values.any((c) => c > 1);
}

class RoutePainter extends CustomPainter {
  RoutePainter({
    required this.points,
    required this.startColor,
    required this.endColor,
    required this.revisitGrid,
    this.strokeScale = 1.0,
    this.marker,
    this.markerColor = AppColors.onAccent,
    this.markerRing = AppColors.roadPaint,
  });

  final List<TrackPoint> points;
  final Color startColor;
  final Color endColor;
  final RouteRevisitGrid revisitGrid;

  /// Thickens the line and end dots for large canvases (the share card).
  final double strokeScale;
  final TrackPoint? marker;
  final Color markerColor;
  final Color markerRing;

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

    final padding = 20.0 * strokeScale;
    final drawW = math.max(1.0, size.width - padding * 2);
    final drawH = math.max(1.0, size.height - padding * 2);

    final latSpan = math.max(1e-5, maxLat - minLat);
    // A degree of longitude is shorter the further you are from the equator.
    final squeeze = math.cos((minLat + maxLat) / 2 * math.pi / 180);
    final lonSpan = math.max(1e-5, (maxLon - minLon) * squeeze);
    final scale = math.min(drawW / lonSpan, drawH / latSpan);

    final xOffset = padding + (drawW - lonSpan * scale) / 2;
    final yOffset = padding + (drawH - latSpan * scale) / 2;

    Offset project(TrackPoint p) {
      final x = xOffset + (p.lon - minLon) * squeeze * scale;
      final y = yOffset + (maxLat - p.lat) * scale;
      return Offset(x, y);
    }

    // Cap rendered segments on multi-hour rides so paint stays O(1) bounded.
    final step = points.length > 400 ? (points.length / 400).ceil() : 1;
    final indices = <int>[0];
    for (var i = step; i < points.length - 1; i += step) {
      indices.add(i);
    }
    indices.add(points.length - 1);
    final lastIndex = points.length - 1;

    // Draw each sampled segment on its own, colored by how far along the
    // ride it falls (direction gradient) and widened where that ground was
    // covered more than once (revisit emphasis) — together these make a
    // backtrack or repeated lap visually distinct from a single pass.
    for (var j = 0; j < indices.length - 1; j++) {
      final fromIdx = indices[j];
      final toIdx = indices[j + 1];
      final from = points[fromIdx];
      final to = points[toIdx];
      final t = lastIndex == 0 ? 0.0 : toIdx / lastIndex;
      final segmentColor = Color.lerp(startColor, endColor, t) ?? startColor;
      final revisited = revisitGrid.isRevisited(from) || revisitGrid.isRevisited(to);

      final segmentPaint = Paint()
        ..color = revisited ? segmentColor : segmentColor.withValues(alpha: 0.82)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (revisited ? 6.5 : 4.0) * strokeScale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final fromPt = project(from);
      final toPt = project(to);
      canvas.drawLine(fromPt, toPt, segmentPaint);
    }

    final first = project(points.first);
    final last = project(points.last);
    canvas.drawCircle(first, 6.0 * strokeScale, Paint()..color = CupertinoColors.white);
    canvas.drawCircle(
      first,
      6.0 * strokeScale,
      Paint()
        ..color = AppColors.onAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * strokeScale,
    );
    canvas.drawCircle(last, 6.0 * strokeScale, Paint()..color = CupertinoColors.systemRed);
    canvas.drawCircle(
      last,
      6.0 * strokeScale,
      Paint()
        ..color = CupertinoColors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 * strokeScale,
    );

    final at = marker;
    if (at != null) {
      final p = project(at);
      canvas.drawCircle(p, 12, Paint()..color = markerRing);
      canvas.drawCircle(p, 8.5, Paint()..color = markerColor);
    }
  }

  @override
  bool shouldRepaint(covariant RoutePainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.marker != marker ||
        oldDelegate.startColor != startColor ||
        oldDelegate.endColor != endColor;
  }
}
