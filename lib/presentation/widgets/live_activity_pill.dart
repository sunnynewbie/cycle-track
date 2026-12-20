import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/utils/ride_math.dart';
import '../bloc/ride/ride_bloc.dart';
import '../bloc/ride/ride_state.dart';
import '../theme/app_colors.dart';

/// Solid yellow banner shown when a ride is active; returns to the Ride tab.
class LiveActivityPill extends StatelessWidget {
  const LiveActivityPill({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      RideBloc,
      RideState,
      ({
        RideStatus status,
        Duration duration,
        double speedMps,
        bool isMetric,
        bool isAutoPaused,
      })
    >(
      selector: (state) => (
        status: state.status,
        duration: state.elapsedDuration,
        speedMps: state.currentSpeedMps,
        isMetric: state.isMetric,
        isAutoPaused: state.isAutoPaused,
      ),
      builder: (context, data) {
        if (data.status == RideStatus.idle) {
          return const SizedBox.shrink();
        }
        final isPaused = data.status == RideStatus.paused;
        final dur = RideUnits.formatDuration(data.duration);
        final spd = RideUnits.speedValue(data.speedMps, isMetric: data.isMetric);
        final spdUnit = RideUnits.speedUnit(isMetric: data.isMetric);
        final statusText = isPaused
            ? (data.isAutoPaused ? 'Auto-paused' : 'Paused')
            : 'Live Ride';

        return Semantics(
          button: true,
          label: '$statusText, $dur, $spd $spdUnit. Tap to return to Ride.',
          excludeSemantics: true,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.accent(context),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  Icon(
                    isPaused
                        ? CupertinoIcons.pause_fill
                        : CupertinoIcons.smallcircle_fill_circle_fill,
                    size: 16,
                    color: AppColors.onAccent,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '$statusText  •  $dur  •  $spd $spdUnit',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.onAccent,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    CupertinoIcons.chevron_right,
                    size: 16,
                    color: AppColors.onAccent,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
