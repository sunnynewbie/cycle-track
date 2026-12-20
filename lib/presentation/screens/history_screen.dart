import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/utils/ride_math.dart';
import '../../core/utils/ride_stats.dart';
import '../../domain/entities/ride.dart';
import '../../domain/repositories/ride_repository.dart';
import '../bloc/history/history_bloc.dart';
import '../bloc/history/history_event.dart';
import '../bloc/history/history_state.dart';
import '../bloc/ride/ride_bloc.dart';
import '../theme/app_colors.dart';
import '../widgets/app_button.dart';
import '../widgets/app_text.dart';
import '../widgets/history_stats_card.dart';
import '../widgets/live_activity_pill.dart';
import '../widgets/ride_row.dart';
import '../widgets/screen_header.dart';

/// Every ride as one road, newest at the top. Longer rides take more road and
/// days off are gaps in it.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.onReturnToRide});

  final VoidCallback onReturnToRide;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  /// Route shapes already asked for. A saved ride's route never changes.
  final _outlines = <Ride, Future<RouteOutline>>{};

  Future<RouteOutline>? _outlineFor(Ride ride) {
    final id = ride.id;
    if (id == null) return null;
    return _outlines[ride] ??= context
        .read<RideRepository>()
        .getRouteOutline(id)
        // The shape is decoration: without it the row still works.
        .catchError((Object _) => <({double lat, double lon})>[]);
  }

  @override
  Widget build(BuildContext context) {
    final isMetric = context.select<RideBloc, bool>((bloc) => bloc.state.isMetric);

    return CupertinoPageScaffold(
      child: Column(
        children: [
          BlocBuilder<HistoryBloc, HistoryState>(
            builder: (context, history) => ScreenHeader(
              title: 'History',
              subtitle: history.rides.isEmpty
                  ? null
                  : AppText(_totals(history.rides, isMetric), role: AppTextRole.caption),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LiveActivityPill(onTap: widget.onReturnToRide),
          ),
          Expanded(
            child: BlocBuilder<HistoryBloc, HistoryState>(
              builder: (context, history) => CustomScrollView(
                slivers: [
                  CupertinoSliverRefreshControl(
                    onRefresh: () async {
                      context.read<HistoryBloc>().add(const HistoryLoaded());
                    },
                  ),
                  ..._content(context, history, isMetric),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _totals(List<Ride> rides, bool isMetric) {
    final meters = rides.fold<double>(0, (sum, r) => sum + r.distanceMeters);
    final distance = RideUnits.distanceValue(meters, isMetric: isMetric);
    final count = rides.length == 1 ? '1 ride' : '${rides.length} rides';
    return '$distance ${RideUnits.distanceUnit(isMetric: isMetric)} in $count';
  }

  Widget _rideAt(int index, List<Ride> rides, double longest, bool isMetric) {
    final ride = rides[index];
    final weekStart = startOfWeek(DateTime.now()).millisecondsSinceEpoch;
    final rest = index + 1 < rides.length
        ? restDaysBetween(rides[index + 1].startedAtMs, ride.startedAtMs)
        : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RideRow(
          ride: ride,
          isMetric: isMetric,
          isThisWeek: ride.startedAtMs >= weekStart,
          lengthFraction: longest > 0 ? ride.distanceMeters / longest : 0,
          outline: _outlineFor(ride),
        ),
        rest > 0 ? _RestDays(days: rest) : const SizedBox(height: 4),
      ],
    );
  }

  List<Widget> _content(BuildContext context, HistoryState history, bool isMetric) {
    switch (history.status) {
      case HistoryStatus.initial:
      case HistoryStatus.loading:
        return const [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CupertinoActivityIndicator()),
          ),
        ];
      case HistoryStatus.failure:
        return [
          _Message(
            icon: CupertinoIcons.exclamationmark_triangle,
            iconColor: AppColors.danger(context),
            title: 'Rides didn’t load',
            body: history.errorMessage ?? 'Could not load rides.',
            action: AppButton(
              label: 'Retry',
              onPressed: () => context.read<HistoryBloc>().add(const HistoryLoaded()),
            ),
          ),
        ];
      case HistoryStatus.ready:
        if (history.rides.isEmpty) {
          return const [
            _Message(
              icon: CupertinoIcons.compass,
              title: 'No Rides Yet',
              body: 'Start your first ride in the Ride tab.',
            ),
          ];
        }
        final longest = history.rides
            .map((ride) => ride.distanceMeters)
            .reduce((a, b) => a > b ? a : b);
        return [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            sliver: SliverToBoxAdapter(
              child: HistoryStatsCard(rides: history.rides, isMetric: isMetric),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverList.builder(
              itemCount: history.rides.length,
              itemBuilder: (context, index) =>
                  _rideAt(index, history.rides, longest, isMetric),
            ),
          ),
        ];
    }
  }
}

/// A gap in the road for days without a ride.
class _RestDays extends StatelessWidget {
  const _RestDays({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.secondaryLabel(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Column(
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    width: 4,
                    height: 4,
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    color: muted,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: AppText(
              days == 1 ? '1 rest day' : '$days rest days',
              role: AppTextRole.caption,
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.body,
    this.iconColor,
    this.action,
  });

  final IconData icon;
  final Color? iconColor;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 48, color: iconColor ?? AppColors.secondaryLabel(context)),
            const SizedBox(height: 14),
            AppText(title, role: AppTextRole.emptyTitle),
            const SizedBox(height: 4),
            AppText(body, role: AppTextRole.body, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}
