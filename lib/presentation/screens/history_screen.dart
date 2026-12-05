import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/utils/ride_math.dart';
import '../../domain/entities/activity_type.dart';
import '../bloc/history/history_bloc.dart';
import '../bloc/history/history_event.dart';
import '../bloc/history/history_state.dart';
import '../bloc/ride/ride_bloc.dart';
import '../bloc/ride/ride_state.dart';
import '../widgets/glass_surface.dart';
import '../widgets/history_stats_card.dart';
import '../widgets/live_activity_pill.dart';
import 'ride_detail_screen.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.onReturnToRide});

  final VoidCallback onReturnToRide;

  String _formatDate(int timestampMs) {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final hour = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year} • $hour:$min';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final navGlassColor = isDark
        ? const Color(0xFF0E1525).withValues(alpha: 0.72)
        : const Color(0xFFF2F6FC).withValues(alpha: 0.72);

    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.transparent,
      child: GlassAmbientBackground(
        child: CustomScrollView(
          slivers: [
            CupertinoSliverNavigationBar(
              backgroundColor: navGlassColor,
              border: null,
              largeTitle: const Text('History'),
            ),
            CupertinoSliverRefreshControl(
              onRefresh: () async {
                context.read<HistoryBloc>().add(const HistoryLoaded());
              },
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Center(child: LiveActivityPill(onTap: onReturnToRide)),
              ),
            ),
            BlocBuilder<HistoryBloc, HistoryState>(
              builder: (context, historyState) {
                if (historyState.status != HistoryStatus.ready ||
                    historyState.rides.isEmpty) {
                  return const SliverToBoxAdapter(child: SizedBox.shrink());
                }
                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: BlocSelector<RideBloc, RideState, bool>(
                      selector: (state) => state.isMetric,
                      builder: (context, isMetric) => HistoryStatsCard(
                        rides: historyState.rides,
                        isMetric: isMetric,
                      ),
                    ),
                  ),
                );
              },
            ),
            BlocBuilder<HistoryBloc, HistoryState>(
              builder: (context, historyState) {
                if (historyState.status == HistoryStatus.loading ||
                    historyState.status == HistoryStatus.initial) {
                  return const SliverFillRemaining(
                    child: Center(child: CupertinoActivityIndicator()),
                  );
                }
                if (historyState.status == HistoryStatus.failure) {
                  return SliverFillRemaining(
                    child: Center(
                      child: GlassSurface(
                        borderRadius: 24,
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              CupertinoIcons.exclamationmark_triangle,
                              size: 40,
                              color: CupertinoColors.systemRed,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              historyState.errorMessage ?? 'Could not load rides.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                color: CupertinoColors.secondaryLabel.resolveFrom(context),
                              ),
                            ),
                            const SizedBox(height: 12),
                            GlassSurface(
                              borderRadius: 999,
                              fillColor: CupertinoColors.systemBlue
                                  .resolveFrom(context)
                                  .withValues(alpha: isDark ? 0.55 : 0.42),
                              interactive: true,
                              child: CupertinoButton(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 12,
                                ),
                                borderRadius: BorderRadius.circular(999),
                                onPressed: () =>
                                    context.read<HistoryBloc>().add(const HistoryLoaded()),
                                child: const Text(
                                  'Retry',
                                  style: TextStyle(
                                    color: CupertinoColors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                if (historyState.rides.isEmpty) {
                  return SliverFillRemaining(
                    child: Center(
                      child: GlassSurface(
                        borderRadius: 24,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 24,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              CupertinoIcons.compass,
                              size: 44,
                              color: CupertinoColors.secondaryLabel.resolveFrom(context),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No Rides Yet',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: CupertinoColors.label.resolveFrom(context),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Start your first ride in the Ride tab.',
                              style: TextStyle(
                                fontSize: 14,
                                color: CupertinoColors.secondaryLabel.resolveFrom(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return BlocSelector<RideBloc, RideState, bool>(
                  selector: (state) => state.isMetric,
                  builder: (context, isMetric) {
                    return SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
                      sliver: SliverList.separated(
                        itemCount: historyState.rides.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final ride = historyState.rides[index];
                          final dist = RideUnits.distanceValue(
                            ride.distanceMeters,
                            isMetric: isMetric,
                          );
                          final distUnit = RideUnits.distanceUnit(isMetric: isMetric);
                          final dur = RideUnits.formatDuration(
                            Duration(milliseconds: ride.durationMs),
                          );
                          final avg = RideUnits.speedValue(
                            ride.avgSpeedMps,
                            isMetric: isMetric,
                          );
                          final spdUnit = RideUnits.speedUnit(isMetric: isMetric);
                          final dateLabel = _formatDate(ride.startedAtMs);

                          return Semantics(
                            button: true,
                            label: '${ride.activityType.label} on $dateLabel, $dist $distUnit, $dur, average $avg $spdUnit',
                            excludeSemantics: true,
                            child: GestureDetector(
                              onTap: () {
                                Navigator.of(context).push(
                                  GlassPageRoute(
                                    builder: (_) => RideDetailScreen(ride: ride),
                                  ),
                                );
                              },
                              child: GlassSurface(
                                borderRadius: 20,
                                interactive: true,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: CupertinoColors.systemBlue.withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        ride.activityType == ActivityType.cycling
                                            ? CupertinoIcons.location_north_fill
                                            : CupertinoIcons.person_alt,
                                        size: 18,
                                        color: CupertinoColors.systemBlue,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            dateLabel,
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                              color: CupertinoColors.label.resolveFrom(context),
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            '$dist $distUnit  •  $dur  •  $avg $spdUnit',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: CupertinoColors.secondaryLabel
                                                  .resolveFrom(context),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const CupertinoListTileChevron(),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
