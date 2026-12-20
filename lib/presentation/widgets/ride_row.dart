import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import '../../core/utils/ride_math.dart';
import '../../domain/entities/activity_type.dart';
import '../../domain/entities/ride.dart';
import '../screens/ride_detail_screen.dart';
import '../theme/app_colors.dart';
import 'app_card.dart';
import 'app_text.dart';

IconData activityIcon(ActivityType type) => switch (type) {
  ActivityType.cycling => Icons.directions_bike,
  ActivityType.runWalk => Icons.directions_run,
};

/// "Dec 20, 2026 • 08:15"
String formatRideDate(int timestampMs) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
  final hour = dt.hour.toString().padLeft(2, '0');
  final minute = dt.minute.toString().padLeft(2, '0');
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year} • $hour:$minute';
}

/// A saved ride in a list, led by its distance. Opens the ride's details.
class RideRow extends StatelessWidget {
  const RideRow({super.key, required this.ride, required this.isMetric});

  final Ride ride;
  final bool isMetric;

  @override
  Widget build(BuildContext context) {
    final distance =
        '${RideUnits.distanceValue(ride.distanceMeters, isMetric: isMetric)} '
        '${RideUnits.distanceUnit(isMetric: isMetric)}';
    final duration = RideUnits.formatDuration(Duration(milliseconds: ride.durationMs));
    final speed = '${RideUnits.speedValue(ride.avgSpeedMps, isMetric: isMetric)} '
        '${RideUnits.speedUnit(isMetric: isMetric)}';
    final date = formatRideDate(ride.startedAtMs);

    return Semantics(
      button: true,
      label: '${ride.activityType.label} on $date, $distance, $duration, average $speed',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).push(
          CupertinoPageRoute<void>(builder: (_) => RideDetailScreen(ride: ride)),
        ),
        child: AppCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.surfaceRaised(context),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  activityIcon(ride.activityType),
                  size: 25,
                  color: AppColors.label(context),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(distance, role: AppTextRole.listTitle),
                    const SizedBox(height: 1),
                    AppText(
                      '$speed  •  $duration',
                      role: AppTextRole.caption,
                      color: AppColors.label(context),
                    ),
                    const SizedBox(height: 2),
                    AppText(date, role: AppTextRole.rowSubtitle),
                  ],
                ),
              ),
              const CupertinoListTileChevron(),
            ],
          ),
        ),
      ),
    );
  }
}
