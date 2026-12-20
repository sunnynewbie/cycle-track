import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/utils/ride_math.dart';
import '../../core/utils/ride_stats.dart';
import '../../domain/entities/activity_type.dart';
import '../../domain/entities/ride.dart';
import '../bloc/history/history_bloc.dart';
import '../bloc/history/history_state.dart';
import '../bloc/ride/ride_bloc.dart';
import '../bloc/ride/ride_event.dart';
import '../bloc/ride/ride_state.dart';
import '../theme/app_colors.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_section_header.dart';
import '../widgets/app_segment.dart';
import '../widgets/app_text.dart';
import '../widgets/effort_timeline.dart';
import '../widgets/ride_row.dart';
import '../widgets/route_canvas.dart';
import '../widgets/screen_header.dart';
import '../widgets/stat_tile.dart';

/// The Ride tab. Before a ride it shows the activity picker and this week's
/// progress; during one, live speed and metrics. Start/Pause/Finish stay
/// pinned at the bottom in every state, so they never need scrolling to.
class LiveRideScreen extends StatelessWidget {
  const LiveRideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocListener<RideBloc, RideState>(
      listenWhen: (prev, curr) =>
          prev.status != curr.status || prev.isAutoPaused != curr.isAutoPaused,
      listener: (context, state) {
        final message = switch (state.status) {
          RideStatus.recording => 'Ride recording started',
          RideStatus.paused =>
            state.isAutoPaused ? 'Ride auto-paused' : 'Ride paused',
          RideStatus.idle => state.lastSavedRide != null ? 'Ride saved' : 'Ride ended',
        };
        SemanticsService.sendAnnouncement(
          View.of(context),
          message,
          TextDirection.ltr,
        );
      },
      child: CupertinoPageScaffold(
        resizeToAvoidBottomInset: false,
        child: BlocSelector<RideBloc, RideState, ({bool isFullScreen, bool isIdle})>(
          selector: (state) => (
            isFullScreen: state.isFullScreen,
            isIdle: state.status == RideStatus.idle,
          ),
          builder: (context, view) => Column(
            children: [
              _RideHeader(isFullScreen: view.isFullScreen),
              const _ErrorBanner(),
              Expanded(
                child: view.isFullScreen
                    ? const _CockpitBody()
                    : view.isIdle
                        ? const _ReadyBody()
                        : const _RecordingBody(),
              ),
              const _RideControls(),
            ],
          ),
        ),
      ),
    );
  }
}

class _RideHeader extends StatelessWidget {
  const _RideHeader({required this.isFullScreen});

  final bool isFullScreen;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      RideBloc,
      RideState,
      ({RideStatus status, bool isAutoPaused, bool isWeakSignal, double? accuracy})
    >(
      selector: (state) => (
        status: state.status,
        isAutoPaused: state.isAutoPaused,
        isWeakSignal: state.isWeakSignal,
        accuracy: state.lastAccuracyMeters,
      ),
      builder: (context, data) {
        void toggleFullScreen() {
          HapticFeedback.selectionClick();
          context.read<RideBloc>().add(const RideFullScreenToggled());
        }

        return ScreenHeader(
          title: switch (data.status) {
            RideStatus.idle => 'Ride',
            RideStatus.recording => 'Recording',
            RideStatus.paused => data.isAutoPaused ? 'Auto-paused' : 'Paused',
          },
          subtitle: data.status == RideStatus.idle
              ? null
              : _SignalLine(isWeak: data.isWeakSignal, accuracy: data.accuracy),
          actions: [
            if (isFullScreen)
              Semantics(
                label: 'Exit full screen GPS mode',
                button: true,
                excludeSemantics: true,
                onTap: toggleFullScreen,
                child: CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  minimumSize: const Size(48, 48),
                  borderRadius: BorderRadius.circular(14),
                  color: AppColors.surfaceRaised(context),
                  onPressed: toggleFullScreen,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.fullscreen_exit,
                        size: 18,
                        color: AppColors.label(context),
                      ),
                      const SizedBox(width: 8),
                      const AppText('Exit', role: AppTextRole.pill),
                    ],
                  ),
                ),
              )
            else
              AppIconButton(
                icon: CupertinoIcons.fullscreen,
                semanticLabel: 'Enter full screen GPS mode',
                onPressed: toggleFullScreen,
              ),
          ],
        );
      },
    );
  }
}

class _SignalLine extends StatelessWidget {
  const _SignalLine({required this.isWeak, required this.accuracy});

  final bool isWeak;
  final double? accuracy;

  @override
  Widget build(BuildContext context) {
    final color = isWeak ? AppColors.warning(context) : AppColors.secondaryLabel(context);
    final text = isWeak
        ? 'Weak GPS signal'
        : accuracy != null
            ? 'GPS ±${accuracy!.round()} m'
            : 'Waiting for GPS';
    return Row(
      children: [
        Icon(
          isWeak
              ? CupertinoIcons.exclamationmark_triangle_fill
              : CupertinoIcons.location_fill,
          size: 13,
          color: color,
        ),
        const SizedBox(width: 5),
        Flexible(
          child: AppText(
            text,
            role: AppTextRole.caption,
            color: color,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// Idle: choose an activity, see this week's progress and the last ride.
class _ReadyBody extends StatelessWidget {
  const _ReadyBody();

  @override
  Widget build(BuildContext context) {
    final isMetric = context.select<RideBloc, bool>((bloc) => bloc.state.isMetric);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        BlocSelector<RideBloc, RideState, ActivityType>(
          selector: (state) => state.activityType,
          builder: (context, selected) => AppSegmentedControl<ActivityType>(
            semanticsLabel: 'Activity type',
            values: ActivityType.values,
            selected: selected,
            labelOf: (type) => type.label,
            iconOf: activityIcon,
            expand: true,
            height: 48,
            onSelect: (type) {
              HapticFeedback.selectionClick();
              context.read<RideBloc>().add(RideActivityTypeChanged(type));
            },
          ),
        ),
        const SizedBox(height: 12),
        BlocBuilder<HistoryBloc, HistoryState>(
          builder: (context, history) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _WeekCard(rides: history.rides, isMetric: isMetric),
              if (history.rides.isNotEmpty) ...[
                const SizedBox(height: 20),
                const AppSectionHeader(title: 'Last ride'),
                const SizedBox(height: 8),
                RideRow(ride: history.rides.first, isMetric: isMetric),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.rides, required this.isMetric});

  final List<Ride> rides;
  final bool isMetric;

  @override
  Widget build(BuildContext context) {
    final stats = computeRideStats(rides);
    final distance =
        RideUnits.distanceValue(stats.weekDistanceMeters, isMetric: isMetric);
    final unit = RideUnits.distanceUnit(isMetric: isMetric);
    final duration = RideUnits.formatDuration(stats.weekDuration);
    final days = stats.currentStreakDays;
    final streak = days == 1 ? '1 day' : '$days days';

    return Semantics(
      label: 'This week: $distance $unit, $duration. Current streak: $streak.',
      excludeSemantics: true,
      child: AppCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppText('This week', role: AppTextRole.statLabel),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  AppText(distance, role: AppTextRole.weekValue),
                  const SizedBox(width: 8),
                  AppText(unit, role: AppTextRole.heroUnit),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: StatTile(label: 'Time', value: duration, card: false),
                ),
                Expanded(
                  child: StatTile(label: 'Streak', value: streak, card: false),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Recording or paused: speed first, then metrics, route and effort.
class _RecordingBody extends StatelessWidget {
  const _RecordingBody();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      children: [
        const _SpeedHero(),
        const SizedBox(height: 16),
        const _DistanceAndDuration(),
        const SizedBox(height: 10),
        BlocSelector<
          RideBloc,
          RideState,
          ({double avg, double moving, double max, bool isMetric})
        >(
          selector: (state) => (
            avg: state.avgSpeedMps,
            moving: state.movingAvgSpeedMps,
            max: state.maxSpeedMps,
            isMetric: state.isMetric,
          ),
          builder: (context, data) {
            String speed(double mps) => RideUnits.speedValue(mps, isMetric: data.isMetric);
            final unit = RideUnits.speedUnit(isMetric: data.isMetric);
            return _TileRow(
              StatTile(
                label: 'Avg speed',
                value: speed(data.avg),
                unit: unit,
                secondaryLine: 'Moving ${speed(data.moving)} $unit',
              ),
              StatTile(
                label: 'Max speed',
                value: speed(data.max),
                unit: unit,
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        BlocSelector<
          RideBloc,
          RideState,
          ({double gain, double loss, int kcal, bool isMetric})
        >(
          selector: (state) => (
            gain: state.elevationGainMeters,
            loss: state.elevationLossMeters,
            kcal: state.caloriesKcal.round(),
            isMetric: state.isMetric,
          ),
          builder: (context, data) {
            final unit = RideUnits.elevationUnit(isMetric: data.isMetric);
            return _TileRow(
              StatTile(
                label: 'Elevation gain',
                value: RideUnits.elevationValue(data.gain, isMetric: data.isMetric),
                unit: unit,
                secondaryLine:
                    'Loss ${RideUnits.elevationValue(data.loss, isMetric: data.isMetric)} $unit',
              ),
              StatTile(label: 'Calories', value: '${data.kcal}', unit: 'kcal'),
            );
          },
        ),
        const SizedBox(height: 10),
        BlocSelector<RideBloc, RideState, List<TrackPoint>>(
          selector: (state) => state.points,
          builder: (context, points) => RouteCanvas(points: points, height: 200),
        ),
        const SizedBox(height: 10),
        BlocSelector<
          RideBloc,
          RideState,
          ({List<TrackPoint> points, double riderWeightKg, ActivityType activityType})
        >(
          selector: (state) => (
            points: state.points,
            riderWeightKg: state.riderWeightKg,
            activityType: state.activityType,
          ),
          builder: (context, data) => EffortTimeline(
            points: data.points,
            riderWeightKg: data.riderWeightKg,
            activityType: data.activityType,
          ),
        ),
      ],
    );
  }
}

/// Full-screen mode: the speed grows to fill whatever height is available.
class _CockpitBody extends StatelessWidget {
  const _CockpitBody();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          const Expanded(flex: 5, child: _SpeedHero(fill: true)),
          const SizedBox(height: 12),
          const _DistanceAndDuration(),
          const SizedBox(height: 10),
          Expanded(
            flex: 4,
            child: BlocSelector<RideBloc, RideState, List<TrackPoint>>(
              selector: (state) => state.points,
              builder: (context, points) => RouteCanvas(
                points: points,
                height: double.infinity,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeedHero extends StatelessWidget {
  const _SpeedHero({this.fill = false});

  final bool fill;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      RideBloc,
      RideState,
      ({
        RideStatus status,
        double speedMps,
        bool isMetric,
        bool isWeakSignal,
        bool isAutoPaused,
      })
    >(
      selector: (state) => (
        status: state.status,
        speedMps: state.currentSpeedMps,
        isMetric: state.isMetric,
        isWeakSignal: state.isWeakSignal,
        isAutoPaused: state.isAutoPaused,
      ),
      builder: (context, data) {
        final status = switch (data.status) {
          RideStatus.idle => 'Ready',
          RideStatus.recording => 'Recording',
          RideStatus.paused => data.isAutoPaused ? 'Auto-paused' : 'Paused',
        };
        final speed = RideUnits.speedValue(data.speedMps, isMetric: data.isMetric);
        final unit = RideUnits.speedUnit(isMetric: data.isMetric);
        final number = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppText(
              speed,
              role: AppTextRole.heroValue,
              // A paused ride reads as "on hold" at a glance.
              color: data.status == RideStatus.paused
                  ? AppColors.secondaryLabel(context)
                  : null,
            ),
            AppText(unit, role: AppTextRole.heroUnit),
          ],
        );

        return Semantics(
          label: 'Status: $status. Current speed: $speed $unit'
              '${data.isWeakSignal ? '. Weak GPS signal' : ''}',
          excludeSemantics: true,
          child: fill
              ? SizedBox.expand(child: FittedBox(child: number))
              : Center(child: FittedBox(fit: BoxFit.scaleDown, child: number)),
        );
      },
    );
  }
}

class _DistanceAndDuration extends StatelessWidget {
  const _DistanceAndDuration();

  @override
  Widget build(BuildContext context) {
    return _TileRow(
      BlocSelector<RideBloc, RideState, ({double meters, bool isMetric})>(
        selector: (state) => (meters: state.distanceMeters, isMetric: state.isMetric),
        builder: (context, data) => StatTile(
          label: 'Distance',
          value: RideUnits.distanceValue(data.meters, isMetric: data.isMetric),
          unit: RideUnits.distanceUnit(isMetric: data.isMetric),
        ),
      ),
      BlocSelector<RideBloc, RideState, Duration>(
        selector: (state) => state.elapsedDuration,
        builder: (context, duration) => StatTile(
          label: 'Duration',
          value: RideUnits.formatDuration(duration),
        ),
      ),
    );
  }
}

/// Two equal-height tiles side by side.
class _TileRow extends StatelessWidget {
  const _TileRow(this.left, this.right);

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          const SizedBox(width: 10),
          Expanded(child: right),
        ],
      ),
    );
  }
}

class _RideControls extends StatelessWidget {
  const _RideControls();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: BlocSelector<
          RideBloc,
          RideState,
          ({RideStatus status, ActivityType activityType})
        >(
          selector: (state) => (status: state.status, activityType: state.activityType),
          builder: (context, data) {
            final bloc = context.read<RideBloc>();
            if (data.status == RideStatus.idle) {
              return AppButton(
                label: data.activityType == ActivityType.cycling
                    ? 'Start Ride'
                    : 'Start Run/Walk',
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  bloc.add(const RideStarted());
                },
              );
            }
            final isRecording = data.status == RideStatus.recording;
            return Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: isRecording ? 'Pause' : 'Resume',
                    icon: isRecording
                        ? CupertinoIcons.pause_fill
                        : CupertinoIcons.play_fill,
                    onPressed: () {
                      if (isRecording) {
                        HapticFeedback.lightImpact();
                        bloc.add(const RidePaused());
                      } else {
                        HapticFeedback.mediumImpact();
                        bloc.add(const RideResumed());
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    label: 'Finish',
                    icon: CupertinoIcons.stop_fill,
                    kind: AppButtonKind.danger,
                    onPressed: () => _confirmFinish(context),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _confirmFinish(BuildContext context) async {
    HapticFeedback.lightImpact();
    final bloc = context.read<RideBloc>();
    final choice = await showCupertinoDialog<String>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Finish Ride?'),
        content: const Text('Save your ride to History or discard this session.'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(ctx).pop('keep'),
            child: const Text('Keep Riding'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(ctx).pop('discard'),
            child: const Text('Discard'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(ctx).pop('save'),
            child: const Text('Finish & Save'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    if (choice == 'save') {
      bloc.add(const RideStopped());
    } else if (choice == 'discard') {
      bloc.add(const RideDiscarded());
    }
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<RideBloc, RideState, String?>(
      selector: (state) => state.errorMessage,
      builder: (context, message) {
        if (message == null) return const SizedBox.shrink();
        final bloc = context.read<RideBloc>();
        final red = AppColors.danger(context);
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: AppCard(
            borderRadius: 16,
            padding: const EdgeInsets.fromLTRB(14, 10, 4, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    CupertinoIcons.exclamationmark_triangle_fill,
                    color: red,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        message,
                        role: AppTextRole.body,
                        color: AppColors.label(context),
                      ),
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(48, 44),
                        onPressed: () => bloc.add(const RideOpenSettingsRequested()),
                        child: AppText(
                          'Open Settings',
                          role: AppTextRole.pill,
                          color: AppColors.accentText(context),
                        ),
                      ),
                    ],
                  ),
                ),
                Semantics(
                  label: 'Dismiss error',
                  button: true,
                  child: CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(48, 48),
                    onPressed: () => bloc.add(const RideErrorCleared()),
                    child: Icon(
                      CupertinoIcons.xmark,
                      color: AppColors.secondaryLabel(context),
                      size: 18,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
