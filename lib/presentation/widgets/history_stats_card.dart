import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/utils/ride_math.dart';
import '../../core/utils/ride_stats.dart';
import '../../domain/entities/ride.dart';
import '../theme/app_colors.dart';
import 'app_card.dart';
import 'app_divider.dart';
import 'stat_tile.dart';

/// Weekly/monthly totals and a riding streak, derived from the full ride
/// history — no new persistence, just aggregation over what's already saved.
class HistoryStatsCard extends StatelessWidget {
  const HistoryStatsCard({super.key, required this.rides, required this.isMetric});

  final List<Ride> rides;
  final bool isMetric;

  @override
  Widget build(BuildContext context) {
    final stats = computeRideStats(rides);
    final labelColor = AppColors.label(context);
    final secondaryColor = AppColors.secondaryLabel(context);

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
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: StatTile(label: 'This Week', value: weekDist, secondaryLine: weekTime, card: false),
                ),
                const AppDivider.vertical(height: 60),
                Expanded(
                  child: StatTile(label: 'This Month', value: monthDist, secondaryLine: monthTime, card: false),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const AppDivider(),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  CupertinoIcons.flame_fill,
                  size: 18,
                  color: stats.currentStreakDays > 0
                      ? AppColors.accentText(context)
                      : secondaryColor,
                ),
                const SizedBox(width: 8),
                Text(
                  'Streak: $streakLabel',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: labelColor),
                ),
                const Spacer(),
                Text(
                  'Best: $bestLabel',
                  style: TextStyle(fontSize: 14, color: secondaryColor),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
