import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import '../../core/utils/ride_math.dart';
import '../../domain/entities/activity_type.dart';
import '../../domain/entities/ride.dart';
import '../screens/ride_detail_screen.dart';
import '../theme/app_colors.dart';
import 'app_text.dart';
import 'road.dart';

IconData activityIcon(ActivityType type) => switch (type) {
  ActivityType.cycling => Icons.directions_bike,
  ActivityType.runWalk => Icons.directions_run,
};

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "Dec 20, 2026 • 08:15"
String formatRideDate(int timestampMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
  final hour = dt.hour.toString().padLeft(2, '0');
  final minute = dt.minute.toString().padLeft(2, '0');
  return '${_months[dt.month - 1]} ${dt.day}, ${dt.year} • $hour:$minute';
}

/// "Today", "Yesterday", "Sat, Dec 19", or with the year for older rides.
String formatRideDay(DateTime start, DateTime now) {
  const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final days = DateTime.utc(now.year, now.month, now.day)
      .difference(DateTime.utc(start.year, start.month, start.day))
      .inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  final date = '${_months[start.month - 1]} ${start.day}';
  return start.year == now.year
      ? '${names[start.weekday - 1]}, $date'
      : '$date, ${start.year}';
}

/// A saved ride as a stretch of road, longer for a longer ride, with the
/// shape of its route. Opens the ride's details.
class RideRow extends StatelessWidget {
  const RideRow({
    super.key,
    required this.ride,
    required this.isMetric,
    required this.isThisWeek,
    required this.lengthFraction,
    required this.outline,
  });

  final Ride ride;
  final bool isMetric;
  final bool isThisWeek;

  /// This ride's distance as a share of the longest ride's.
  final double lengthFraction;
  final Future<RouteOutline>? outline;

  @override
  Widget build(BuildContext context) {
    final start = DateTime.fromMillisecondsSinceEpoch(ride.startedAtMs);
    final distance =
        '${RideUnits.distanceValue(ride.distanceMeters, isMetric: isMetric)} '
        '${RideUnits.distanceUnit(isMetric: isMetric)}';
    final duration = RideUnits.formatDuration(Duration(milliseconds: ride.durationMs));
    final speed = '${RideUnits.speedValue(ride.avgSpeedMps, isMetric: isMetric)} '
        '${RideUnits.speedUnit(isMetric: isMetric)}';
    final isRun = ride.activityType == ActivityType.runWalk;

    return Semantics(
      button: true,
      label: '${ride.activityType.label} on ${formatRideDate(ride.startedAtMs)}, '
          '$distance, $duration, average $speed',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).push(
          CupertinoPageRoute<void>(builder: (_) => RideDetailScreen(ride: ride)),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: 64 + 70 * lengthFraction),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RoadPiece(isThisWeek: isThisWeek),
                const SizedBox(width: 24),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: AppColors.separator(context)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppText(distance, role: AppTextRole.listTitle),
                              AppText(
                                '${formatRideDay(start, DateTime.now())}, $duration',
                                role: AppTextRole.caption,
                              ),
                              if (isRun) const AppText('Run / Walk', role: AppTextRole.caption),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox.square(
                          dimension: 52,
                          child: FutureBuilder<RouteOutline>(
                            future: outline,
                            builder: (context, snapshot) => CustomPaint(
                              painter: _OutlinePainter(
                                snapshot.data ?? const [],
                                AppColors.label(context),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OutlinePainter extends CustomPainter {
  const _OutlinePainter(this.outline, this.color);

  final RouteOutline outline;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (outline.length < 2) return;
    final lats = outline.map((p) => p.lat);
    final lons = outline.map((p) => p.lon);
    final minLat = lats.reduce(math.min);
    final maxLat = lats.reduce(math.max);
    final minLon = lons.reduce(math.min);
    final maxLon = lons.reduce(math.max);
    // A degree of longitude is shorter the further you are from the equator.
    final squeeze = math.cos((minLat + maxLat) / 2 * math.pi / 180);
    final width = (maxLon - minLon) * squeeze;
    final height = maxLat - minLat;
    final scale = (size.shortestSide - 6) / math.max(1e-6, math.max(width, height));

    final path = Path();
    for (final (i, p) in outline.indexed) {
      final x = size.width / 2 + ((p.lon - minLon) * squeeze - width / 2) * scale;
      final y = size.height / 2 + ((maxLat - p.lat) - height / 2) * scale;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_OutlinePainter old) => old.outline != outline || old.color != color;
}
