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
import '../widgets/app_text.dart';
import '../widgets/effort_timeline.dart';
import '../widgets/road.dart';
import '../widgets/route_canvas.dart';
import '../widgets/screen_header.dart';
import '../widgets/stat_row.dart';

/// The Ride tab. Before a ride it draws this week as a road that ends at the
/// Start button; during one, only speed, distance and time, with everything
/// else one tap away. The buttons stay pinned at the bottom in every state.
class LiveRideScreen extends StatefulWidget {
  const LiveRideScreen({super.key});

  @override
  State<LiveRideScreen> createState() => _LiveRideScreenState();
}

class _LiveRideScreenState extends State<LiveRideScreen> {
  bool _showAllStats = false;

  @override
  Widget build(BuildContext context) {
    return BlocListener<RideBloc, RideState>(
      listenWhen: (prev, curr) =>
          prev.status != curr.status || prev.isAutoPaused != curr.isAutoPaused,
      listener: (context, state) {
        if (state.status == RideStatus.idle && _showAllStats) {
          setState(() => _showAllStats = false);
        }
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
      child: PopScope(
        // Back leaves the stats first, not the app.
        canPop: !_showAllStats,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _showAllStats = false);
        },
        child: CupertinoPageScaffold(
          resizeToAvoidBottomInset: false,
          child: BlocSelector<RideBloc, RideState, bool>(
            selector: (state) => state.status == RideStatus.idle,
            builder: (context, isIdle) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _ErrorBanner(),
                Expanded(
                  child: isIdle
                      ? const _ReadyBody()
                      : _showAllStats
                          ? const _AllStatsBody()
                          : _RecordingBody(
                              onShowAll: () => setState(() => _showAllStats = true),
                            ),
                ),
                const _RideControls(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Idle: this week's road, running down to the Start button.
class _ReadyBody extends StatelessWidget {
  const _ReadyBody();

  @override
  Widget build(BuildContext context) {
    final isMetric = context.select<RideBloc, bool>((bloc) => bloc.state.isMetric);
    return BlocBuilder<HistoryBloc, HistoryState>(
      builder: (context, history) => LayoutBuilder(
        builder: (context, viewport) => SingleChildScrollView(
          padding: EdgeInsets.zero,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: viewport.maxHeight),
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _WeekSummary(rides: history.rides, isMetric: isMetric),
                        ),
                        const RoadStrip(),
                      ],
                    ),
                  ),
                  Expanded(
                    child: WeekRoad(days: weekDays(history.rides), isMetric: isMetric),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WeekSummary extends StatelessWidget {
  const _WeekSummary({required this.rides, required this.isMetric});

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
      header: true,
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 18, 0, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppText('Your road this week', role: AppTextRole.heading),
            const SizedBox(height: 2),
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
            AppText(
              days > 0 ? '$duration riding, $streak in a row' : '$duration riding',
              role: AppTextRole.statLabel,
            ),
          ],
        ),
      ),
    );
  }
}

/// Recording or paused: three big numbers beside the current kilometer.
class _RecordingBody extends StatelessWidget {
  const _RecordingBody({required this.onShowAll});

  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: 150,
          child: BlocSelector<RideBloc, RideState, ({double meters, bool isMetric})>(
            selector: (state) => (meters: state.distanceMeters, isMetric: state.isMetric),
            builder: (context, data) =>
                KilometerRoad(meters: data.meters, isMetric: data.isMetric),
          ),
        ),
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, viewport) => SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: viewport.maxHeight),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(100, top + 14, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        // Clear of the next kilometer's stone.
                        padding: EdgeInsets.only(left: 44),
                        child: _StatusLine(),
                      ),
                      SizedBox(height: viewport.maxWidth > 560 ? 8 : 36),
                      if (viewport.maxWidth > 560)
                        // Landscape: side by side, so nothing needs scrolling.
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Expanded(
                              child: Padding(
                                // Beside the stone rather than under it.
                                padding: EdgeInsets.only(left: 52),
                                child: _SpeedHero(),
                              ),
                            ),
                            const SizedBox(width: 24),
                            Expanded(child: _DistanceAndTime(onShowAll: onShowAll)),
                          ],
                        )
                      else ...[
                        const _SpeedHero(),
                        const SizedBox(height: 26),
                        _DistanceAndTime(onShowAll: onShowAll),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DistanceAndTime extends StatelessWidget {
  const _DistanceAndTime({required this.onShowAll});

  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BlocSelector<RideBloc, RideState, ({double meters, bool isMetric})>(
          selector: (state) => (meters: state.distanceMeters, isMetric: state.isMetric),
          builder: (context, data) => _BigStat(
            label: 'Distance',
            value: RideUnits.distanceValue(data.meters, isMetric: data.isMetric),
            unit: RideUnits.distanceUnit(isMetric: data.isMetric),
          ),
        ),
        const SizedBox(height: 18),
        BlocSelector<RideBloc, RideState, Duration>(
          selector: (state) => state.elapsedDuration,
          builder: (context, duration) => _BigStat(
            label: 'Time',
            value: RideUnits.formatDuration(duration),
          ),
        ),
        const SizedBox(height: 10),
        AppTextLink(label: 'Show all stats', onPressed: onShowAll),
      ],
    );
  }
}

/// "Recording" or "Paused", with GPS quality underneath.
class _StatusLine extends StatelessWidget {
  const _StatusLine();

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
      builder: (context, data) => SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            AppText(
              switch (data.status) {
                RideStatus.idle => '',
                RideStatus.recording => 'Recording',
                RideStatus.paused => data.isAutoPaused ? 'Auto-paused' : 'Paused',
              },
              role: AppTextRole.heading,
            ),
            _SignalLine(isWeak: data.isWeakSignal, accuracy: data.accuracy),
          ],
        ),
      ),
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
      mainAxisSize: MainAxisSize.min,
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

class _SpeedHero extends StatelessWidget {
  const _SpeedHero();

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

        return Semantics(
          label: 'Status: $status. Current speed: $speed $unit'
              '${data.isWeakSignal ? '. Weak GPS signal' : ''}',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: AppText(
                  speed,
                  role: AppTextRole.heroValue,
                  // A paused ride reads as "on hold" at a glance.
                  color: data.status == RideStatus.paused
                      ? AppColors.secondaryLabel(context)
                      : null,
                ),
              ),
              AppText(unit, role: AppTextRole.heroUnit),
            ],
          ),
        );
      },
    );
  }
}

class _BigStat extends StatelessWidget {
  const _BigStat({required this.label, required this.value, this.unit = ''});

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: unit.isEmpty ? '$label: $value' : '$label: $value $unit',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(label, role: AppTextRole.statLabel),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                AppText(value, role: AppTextRole.bigValue),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  AppText(unit, role: AppTextRole.heroUnit),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Everything the main recording view leaves out, still updating live.
class _AllStatsBody extends StatelessWidget {
  const _AllStatsBody();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const ScreenHeader(title: 'All stats', showBack: true),
        Expanded(
          child: BlocBuilder<RideBloc, RideState>(
            builder: (context, state) {
              final isMetric = state.isMetric;
              String speed(double mps) => RideUnits.speedValue(mps, isMetric: isMetric);
              String height(double m) => RideUnits.elevationValue(m, isMetric: isMetric);
              final speedUnit = RideUnits.speedUnit(isMetric: isMetric);
              final heightUnit = RideUnits.elevationUnit(isMetric: isMetric);
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  StatRow(
                    label: 'Distance',
                    value: RideUnits.distanceValue(
                      state.distanceMeters,
                      isMetric: isMetric,
                    ),
                    unit: RideUnits.distanceUnit(isMetric: isMetric),
                  ),
                  StatRow(
                    label: 'Time',
                    value: RideUnits.formatDuration(state.elapsedDuration),
                  ),
                  StatRow(
                    label: 'Average speed',
                    value: speed(state.avgSpeedMps),
                    unit: speedUnit,
                  ),
                  StatRow(
                    label: 'Moving average',
                    value: speed(state.movingAvgSpeedMps),
                    unit: speedUnit,
                  ),
                  StatRow(
                    label: 'Max speed',
                    value: speed(state.maxSpeedMps),
                    unit: speedUnit,
                  ),
                  StatRow(
                    label: 'Climbed',
                    value: height(state.elevationGainMeters),
                    unit: heightUnit,
                  ),
                  StatRow(
                    label: 'Descended',
                    value: height(state.elevationLossMeters),
                    unit: heightUnit,
                  ),
                  StatRow(
                    label: 'Calories',
                    value: '${state.caloriesKcal.round()}',
                    unit: 'kcal',
                  ),
                  const SizedBox(height: 20),
                  RouteCanvas(points: state.points, height: 200),
                  const SizedBox(height: 12),
                  EffortTimeline(
                    points: state.points,
                    riderWeightKg: state.riderWeightKg,
                    activityType: state.activityType,
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _RideControls extends StatelessWidget {
  const _RideControls();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      RideBloc,
      RideState,
      ({RideStatus status, ActivityType activityType, bool isFullScreen})
    >(
      selector: (state) => (
        status: state.status,
        activityType: state.activityType,
        isFullScreen: state.isFullScreen,
      ),
      builder: (context, data) {
        final bloc = context.read<RideBloc>();
        final isIdle = data.status == RideStatus.idle;
        final isRecording = data.status == RideStatus.recording;
        final isCycling = data.activityType == ActivityType.cycling;

        return DecoratedBox(
          decoration: BoxDecoration(
            border: isIdle
                ? null
                : Border(top: BorderSide(color: AppColors.separator(context))),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              // Idle: no gap above, so the road runs straight into Start.
              padding: EdgeInsets.fromLTRB(16, isIdle ? 0 : 16, 16, isIdle ? 4 : 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isIdle) ...[
                    AppButton(
                      label: isCycling ? 'Start Ride' : 'Start Run/Walk',
                      onPressed: () {
                        HapticFeedback.mediumImpact();
                        bloc.add(const RideStarted());
                      },
                    ),
                    AppTextLink(
                      label: isCycling ? 'Switch to run or walk' : 'Switch to bicycle ride',
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        bloc.add(
                          RideActivityTypeChanged(
                            isCycling ? ActivityType.runWalk : ActivityType.cycling,
                          ),
                        );
                      },
                    ),
                  ] else
                    Row(
                      children: [
                        Expanded(
                          child: AppButton(
                            label: isRecording ? 'Pause' : 'Resume',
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
                        const SizedBox(width: 12),
                        Expanded(
                          child: AppButton(
                            label: 'Finish',
                            kind: AppButtonKind.danger,
                            onPressed: () => _confirmFinish(context),
                          ),
                        ),
                      ],
                    ),
                  if (data.isFullScreen)
                    AppTextLink(
                      label: 'Exit full screen',
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        bloc.add(const RideFullScreenToggled());
                      },
                    ),
                ],
              ),
            ),
          ),
        );
      },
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
          padding: EdgeInsets.fromLTRB(
            16,
            MediaQuery.paddingOf(context).top + 8,
            16,
            0,
          ),
          child: AppCard(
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
