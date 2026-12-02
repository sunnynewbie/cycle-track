import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/utils/ride_math.dart';
import '../../core/utils/ride_stats.dart';
import '../../domain/entities/ride.dart';
import 'glass_surface.dart';

/// Weekly/monthly totals and a riding streak, derived from the full ride
/// history — no new persistence, just aggregation over what's already saved.
class HistoryStatsCard extends StatelessWidget {
  const HistoryStatsCard({super.key, required this.rides, required this.isMetric});

  final List<Ride> rides;
  final bool isMetric;

  @override
  Widget build(BuildContext context) {
    final stats = computeRideStats(rides);
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final secondaryColor = CupertinoColors.secondaryLabel.resolveFrom(context);

    final weekDist =
        '${RideUnits.distanceValue(stats.weekDistanceMeters, isMetric: isMetric)} ${RideUnits.distanceUnit(isMetric: isMetric)}';
    final monthDist =
        '${RideUnits.distanceValue(stats.monthDistanceMeters, isMetric: isMetric)} ${RideUnits.distanceUnit(isMetric: isMetric)}';
    final weekTime = RideUnits.formatDuration(stats.weekDuration);
    final monthTime = RideUnits.formatDuration(stats.monthDuration);
    String daysLabel(int days) => days == 1 ? '1 day' : '$days days';
    final streakLabel = daysLabel(stats.currentStreakDays);
    final bestLabel = daysLabel(stats.longestStreakDays);

    return Semantics(
      label: 'This week: $weekDist, $weekTime. This month: $monthDist, $monthTime. '
          'Current streak: $streakLabel, best streak $bestLabel.',
      excludeSemantics: true,
      child: GlassSurface(
        borderRadius: 22,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _StatColumn(
                    label: 'This Week',
                    primary: weekDist,
                    secondary: weekTime,
                    labelColor: labelColor,
                    secondaryColor: secondaryColor,
                  ),
                ),
                _VerticalDivider(color: secondaryColor),
                Expanded(
                  child: _StatColumn(
                    label: 'This Month',
                    primary: monthDist,
                    secondary: monthTime,
                    labelColor: labelColor,
                    secondaryColor: secondaryColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              height: 0.5,
              color: CupertinoColors.separator.resolveFrom(context).withValues(alpha: 0.35),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  CupertinoIcons.flame_fill,
                  size: 18,
                  color: stats.currentStreakDays > 0
                      ? CupertinoColors.systemOrange.resolveFrom(context)
                      : secondaryColor,
                ),
                const SizedBox(width: 8),
                Text(
                  'Streak: $streakLabel',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: labelColor),
                ),
                const Spacer(),
                Text(
                  'Best: $bestLabel',
                  style: TextStyle(fontSize: 13, color: secondaryColor),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  const _StatColumn({
    required this.label,
    required this.primary,
    required this.secondary,
    required this.labelColor,
    required this.secondaryColor,
  });

  final String label;
  final String primary;
  final String secondary;
  final Color labelColor;
  final Color secondaryColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: secondaryColor),
        ),
        const SizedBox(height: 4),
        Text(
          primary,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: labelColor),
        ),
        Text(secondary, style: TextStyle(fontSize: 12, color: secondaryColor)),
      ],
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  const _VerticalDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Container(width: 0.5, height: 44, color: color.withValues(alpha: 0.25)),
    );
  }
}
