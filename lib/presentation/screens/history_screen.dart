import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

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

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.onReturnToRide});

  final VoidCallback onReturnToRide;

  @override
  Widget build(BuildContext context) {
    final isMetric = context.select<RideBloc, bool>((bloc) => bloc.state.isMetric);

    return CupertinoPageScaffold(
      child: Column(
        children: [
          const ScreenHeader(title: 'History'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LiveActivityPill(onTap: onReturnToRide),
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
        return [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            sliver: SliverToBoxAdapter(
              child: HistoryStatsCard(rides: history.rides, isMetric: isMetric),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverList.separated(
              itemCount: history.rides.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) =>
                  RideRow(ride: history.rides[index], isMetric: isMetric),
            ),
          ),
        ];
    }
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
