import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/utils/ride_math.dart';
import '../bloc/ride/ride_bloc.dart';
import '../bloc/ride/ride_state.dart';
import 'glass_surface.dart';

/// Compact Dynamic Island-style Liquid Glass pill shown when a ride is active.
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
        final dotColor = CupertinoDynamicColor.resolve(
          isPaused ? CupertinoColors.systemOrange : CupertinoColors.systemGreen,
          context,
        );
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
            child: GlassSurface(
              borderRadius: 999,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$statusText  •  $dur  •  $spd $spdUnit',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: CupertinoColors.label.resolveFrom(context),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    CupertinoIcons.chevron_right,
                    size: 14,
                    color: CupertinoColors.secondaryLabel.resolveFrom(context),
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
