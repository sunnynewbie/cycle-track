import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/utils/ride_math.dart';
import '../../domain/entities/activity_type.dart';
import '../../domain/entities/ride.dart';
import '../bloc/ride/ride_bloc.dart';
import '../bloc/ride/ride_event.dart';
import '../bloc/ride/ride_state.dart';
import '../widgets/effort_timeline.dart';
import '../widgets/glass_surface.dart';
import '../widgets/route_canvas.dart';

class LiveRideScreen extends StatelessWidget {
  const LiveRideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final navGlassColor = isDark
        ? const Color(0xFF0E1525).withValues(alpha: 0.72)
        : const Color(0xFFF2F6FC).withValues(alpha: 0.72);

    return BlocListener<RideBloc, RideState>(
      listenWhen: (prev, curr) => prev.status != curr.status,
      listener: (context, state) {
        final message = switch (state.status) {
          RideStatus.recording => 'Ride recording started',
          RideStatus.paused => 'Ride paused',
          RideStatus.idle => state.lastSavedRide != null ? 'Ride saved' : 'Ride ended',
        };
        SemanticsService.sendAnnouncement(
          View.of(context),
          message,
          TextDirection.ltr,
        );
      },
      child: BlocSelector<RideBloc, RideState, bool>(
        selector: (state) => state.isFullScreen,
        builder: (context, isFullScreen) {
          if (isFullScreen) {
            return _FullScreenCockpit(onFinish: () => _confirmFinish(context));
          }
          return CupertinoPageScaffold(
            backgroundColor: CupertinoColors.transparent,
            child: GlassAmbientBackground(
              child: CustomScrollView(
                slivers: [
                  CupertinoSliverNavigationBar(
                    backgroundColor: navGlassColor,
                    border: null,
                    largeTitle: const Text('Ride'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BlocSelector<RideBloc, RideState, bool>(
                          selector: (state) => state.isMetric,
                          builder: (context, isMetric) => _UnitTogglePill(
                            isMetric: isMetric,
                            onToggle: () {
                              HapticFeedback.selectionClick();
                              context.read<RideBloc>().add(const RideUnitsToggled());
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Semantics(
                          label: 'Enter full screen GPS mode',
                          button: true,
                          child: GlassSurface(
                            borderRadius: 999,
                            interactive: true,
                            child: CupertinoButton(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(34, 34),
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                context.read<RideBloc>().add(const RideFullScreenToggled());
                              },
                              child: const Icon(CupertinoIcons.fullscreen, size: 17),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    BlocSelector<RideBloc, RideState, String?>(
                      selector: (state) => state.errorMessage,
                      builder: (context, error) {
                        if (error == null) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _ErrorBanner(
                            message: error,
                            onOpenSettings: () => context
                                .read<RideBloc>()
                                .add(const RideOpenSettingsRequested()),
                            onDismiss: () =>
                                context.read<RideBloc>().add(const RideErrorCleared()),
                          ),
                        );
                      },
                    ),
                    BlocSelector<RideBloc, RideState, ({RideStatus status, ActivityType activityType})>(
                      selector: (state) => (status: state.status, activityType: state.activityType),
                      builder: (context, data) {
                        if (data.status != RideStatus.idle) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _ActivityTypePicker(
                            selected: data.activityType,
                            onSelect: (type) {
                              HapticFeedback.selectionClick();
                              context.read<RideBloc>().add(RideActivityTypeChanged(type));
                            },
                          ),
                        );
                      },
                    ),
                    BlocSelector<
                      RideBloc,
                      RideState,
                      ({
                        RideStatus status,
                        double speedMps,
                        double? accuracy,
                        bool isMetric,
                        bool isWeakSignal,
                      })
                    >(
                      selector: (state) => (
                        status: state.status,
                        speedMps: state.currentSpeedMps,
                        accuracy: state.lastAccuracyMeters,
                        isMetric: state.isMetric,
                        isWeakSignal: state.isWeakSignal,
                      ),
                      builder: (context, data) => _SpeedHeroCard(
                        status: data.status,
                        speedMps: data.speedMps,
                        accuracyMeters: data.accuracy,
                        isMetric: data.isMetric,
                        isWeakSignal: data.isWeakSignal,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: BlocSelector<
                            RideBloc,
                            RideState,
                            ({double distanceMeters, bool isMetric})
                          >(
                            selector: (state) => (
                              distanceMeters: state.distanceMeters,
                              isMetric: state.isMetric,
                            ),
                            builder: (context, data) => _MetricTile(
                              icon: CupertinoIcons.map_pin_ellipse,
                              iconColor: CupertinoColors.systemBlue,
                              label: 'Distance',
                              value: RideUnits.distanceValue(
                                data.distanceMeters,
                                isMetric: data.isMetric,
                              ),
                              unit: RideUnits.distanceUnit(isMetric: data.isMetric),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: BlocSelector<RideBloc, RideState, Duration>(
                            selector: (state) => state.elapsedDuration,
                            builder: (context, duration) => _MetricTile(
                              icon: CupertinoIcons.timer,
                              iconColor: CupertinoColors.systemIndigo,
                              label: 'Duration',
                              value: RideUnits.formatDuration(duration),
                              unit: '',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: BlocSelector<
                            RideBloc,
                            RideState,
                            ({double avgSpeedMps, double movingAvgSpeedMps, bool isMetric})
                          >(
                            selector: (state) => (
                              avgSpeedMps: state.avgSpeedMps,
                              movingAvgSpeedMps: state.movingAvgSpeedMps,
                              isMetric: state.isMetric,
                            ),
                            builder: (context, data) => _MetricTile(
                              icon: CupertinoIcons.speedometer,
                              iconColor: CupertinoColors.systemOrange,
                              label: 'Avg Speed',
                              value: RideUnits.speedValue(
                                data.avgSpeedMps,
                                isMetric: data.isMetric,
                              ),
                              unit: RideUnits.speedUnit(isMetric: data.isMetric),
                              secondaryLine:
                                  'Moving: ${RideUnits.speedValue(data.movingAvgSpeedMps, isMetric: data.isMetric)} ${RideUnits.speedUnit(isMetric: data.isMetric)}',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: BlocSelector<
                            RideBloc,
                            RideState,
                            ({
                              double elevationGainMeters,
                              double elevationLossMeters,
                              bool isMetric,
                            })
                          >(
                            selector: (state) => (
                              elevationGainMeters: state.elevationGainMeters,
                              elevationLossMeters: state.elevationLossMeters,
                              isMetric: state.isMetric,
                            ),
                            builder: (context, data) => _MetricTile(
                              icon: CupertinoIcons.arrow_up_right,
                              iconColor: CupertinoColors.systemGreen,
                              label: 'Elev Gain',
                              value: RideUnits.elevationValue(
                                data.elevationGainMeters,
                                isMetric: data.isMetric,
                              ),
                              unit: RideUnits.elevationUnit(isMetric: data.isMetric),
                              secondaryLine:
                                  '↓ ${RideUnits.elevationValue(data.elevationLossMeters, isMetric: data.isMetric)} ${RideUnits.elevationUnit(isMetric: data.isMetric)}',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: BlocSelector<RideBloc, RideState, double>(
                        selector: (state) => state.caloriesKcal,
                        builder: (context, kcal) => _MetricTile(
                          icon: CupertinoIcons.flame_fill,
                          iconColor: CupertinoColors.systemRed,
                          label: 'Calories',
                          value: kcal.round().toString(),
                          unit: 'kcal',
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    BlocSelector<RideBloc, RideState, List<TrackPoint>>(
                      selector: (state) => state.points,
                      builder: (context, points) => RouteCanvas(points: points),
                    ),
                    const SizedBox(height: 14),
                    BlocSelector<
                      RideBloc,
                      RideState,
                      ({
                        List<TrackPoint> points,
                        double riderWeightKg,
                        ActivityType activityType,
                      })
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
                    const SizedBox(height: 22),
                    BlocSelector<RideBloc, RideState, ({RideStatus status, ActivityType activityType})>(
                      selector: (state) => (status: state.status, activityType: state.activityType),
                      builder: (context, data) {
                        final reduceMotion = MediaQuery.disableAnimationsOf(context);
                        return AnimatedSwitcher(
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 260),
                          switchInCurve: Curves.easeOutBack,
                          switchOutCurve: Curves.easeIn,
                          transitionBuilder: (child, anim) => ScaleTransition(
                            scale: Tween<double>(begin: 0.92, end: 1.0).animate(anim),
                            child: child,
                          ),
                          child: KeyedSubtree(
                            key: ValueKey(data.status),
                            child: _RideControls(
                              status: data.status,
                              activityType: data.activityType,
                              onStart: () {
                                HapticFeedback.mediumImpact();
                                context.read<RideBloc>().add(const RideStarted());
                              },
                              onPause: () {
                                HapticFeedback.lightImpact();
                                context.read<RideBloc>().add(const RidePaused());
                              },
                              onResume: () {
                                HapticFeedback.mediumImpact();
                                context.read<RideBloc>().add(const RideResumed());
                              },
                              onFinish: () => _confirmFinish(context),
                            ),
                          ),
                        );
                      },
                    ),
                  ]),
                ),
              ),
            ],
          ),
        ),
      );
        },
      ),
    );
  }

  Future<void> _confirmFinish(BuildContext context) async {
    HapticFeedback.lightImpact();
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
      context.read<RideBloc>().add(const RideStopped());
    } else if (choice == 'discard') {
      context.read<RideBloc>().add(const RideDiscarded());
    }
  }
}

class _SpeedHeroCard extends StatelessWidget {
  const _SpeedHeroCard({
    required this.status,
    required this.speedMps,
    required this.accuracyMeters,
    required this.isMetric,
    this.isWeakSignal = false,
  });

  final RideStatus status;
  final double speedMps;
  final double? accuracyMeters;
  final bool isMetric;
  final bool isWeakSignal;

  @override
  Widget build(BuildContext context) {
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final secondaryColor = CupertinoColors.secondaryLabel.resolveFrom(context);
    final warnColor = CupertinoColors.systemOrange.resolveFrom(context);

    final (statusLabel, statusColor) = switch (status) {
      RideStatus.idle => ('Ready', CupertinoColors.systemGrey),
      RideStatus.recording => ('Recording', CupertinoColors.systemGreen),
      RideStatus.paused => ('Paused', CupertinoColors.systemOrange),
    };

    final speedStr = RideUnits.speedValue(speedMps, isMetric: isMetric);
    final unitStr = RideUnits.speedUnit(isMetric: isMetric);
    final accuracyLabel = isWeakSignal
        ? 'Weak GPS signal'
        : accuracyMeters != null
            ? 'GPS ±${accuracyMeters!.round()} m'
            : null;

    return Semantics(
      label: 'Status: $statusLabel. Current speed: $speedStr $unitStr'
          '${isWeakSignal ? '. Weak GPS signal' : ''}',
      excludeSemantics: true,
      child: GlassSurface(
        borderRadius: 28,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _StatusPill(label: statusLabel, color: statusColor),
                if (accuracyLabel != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isWeakSignal) ...[
                        Icon(
                          CupertinoIcons.exclamationmark_triangle_fill,
                          size: 12,
                          color: warnColor,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        accuracyLabel,
                        style: TextStyle(
                          fontSize: 12,
                          color: isWeakSignal ? warnColor : secondaryColor,
                          fontWeight: isWeakSignal ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                speedStr,
                style: TextStyle(
                  fontSize: 72,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -2.0,
                  color: labelColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Text(
              unitStr,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: secondaryColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final resolved = CupertinoDynamicColor.resolve(color, context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: resolved.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: resolved.withValues(alpha: 0.30), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: resolved, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: resolved,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.unit,
    this.secondaryLine,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String unit;
  final String? secondaryLine;

  @override
  Widget build(BuildContext context) {
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final secondaryColor = CupertinoColors.secondaryLabel.resolveFrom(context);
    final spoken = unit.isEmpty ? '$label: $value' : '$label: $value $unit';

    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: GlassSurface(
        borderRadius: 22,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 17, color: iconColor),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: secondaryColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: labelColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (unit.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    Text(
                      unit,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: secondaryColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (secondaryLine != null) ...[
              const SizedBox(height: 2),
              Text(
                secondaryLine!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: secondaryColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RideControls extends StatelessWidget {
  const _RideControls({
    required this.status,
    required this.activityType,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onFinish,
  });

  final RideStatus status;
  final ActivityType activityType;
  final VoidCallback onStart;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    if (status == RideStatus.idle) {
      final label = activityType == ActivityType.cycling ? 'Start Ride' : 'Start Run/Walk';
      return _GlassActionButton(
        label: label,
        tint: CupertinoColors.systemBlue,
        onPressed: onStart,
      );
    }

    return Row(
      children: [
        Expanded(
          child: _GlassActionButton(
            label: status == RideStatus.recording ? 'Pause' : 'Resume',
            tint: status == RideStatus.recording
                ? CupertinoColors.systemOrange
                : CupertinoColors.systemGreen,
            onPressed: status == RideStatus.recording ? onPause : onResume,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _GlassActionButton(
            label: 'Finish',
            tint: CupertinoColors.systemRed,
            onPressed: onFinish,
          ),
        ),
      ],
    );
  }
}

class _GlassActionButton extends StatelessWidget {
  const _GlassActionButton({
    required this.label,
    required this.tint,
    required this.onPressed,
  });

  final String label;
  final Color tint;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final resolvedTint = CupertinoDynamicColor.resolve(tint, context);
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    return SizedBox(
      width: double.infinity,
      child: GlassSurface(
        borderRadius: 999,
        fillColor: resolvedTint.withValues(alpha: isDark ? 0.55 : 0.42),
        interactive: true,
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(vertical: 16),
          borderRadius: BorderRadius.circular(999),
          onPressed: onPressed,
          // Forces the glass pill (which auto-sizes to this child's own
          // footprint for the squash-and-stretch effect) to claim the full
          // width given to the button, instead of shrink-wrapping to the
          // label text — otherwise "Pause"/"Resume" and "Finish" render as
          // mismatched, narrower pills instead of evenly filling their row.
          child: SizedBox(
            width: double.infinity,
            child: Center(
              child: Text(
                label,
                style: const TextStyle(
                  color: CupertinoColors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UnitTogglePill extends StatelessWidget {
  const _UnitTogglePill({required this.isMetric, required this.onToggle});

  final bool isMetric;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Distance and speed units, currently ${isMetric ? "kilometers" : "miles"}',
      child: GlassSurface(
        borderRadius: 999,
        padding: const EdgeInsets.all(3),
        interactive: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _GlassSegment(
              label: 'km',
              selected: isMetric,
              onTap: () {
                if (!isMetric) onToggle();
              },
            ),
            _GlassSegment(
              label: 'mi',
              selected: !isMetric,
              onTap: () {
                if (isMetric) onToggle();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityTypePicker extends StatelessWidget {
  const _ActivityTypePicker({required this.selected, required this.onSelect});

  final ActivityType selected;
  final ValueChanged<ActivityType> onSelect;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Activity type, currently ${selected.label}',
      child: GlassSurface(
        borderRadius: 999,
        padding: const EdgeInsets.all(3),
        interactive: true,
        child: Row(
          children: [
            Expanded(
              child: _GlassSegment(
                label: ActivityType.cycling.label,
                icon: CupertinoIcons.speedometer,
                selected: selected == ActivityType.cycling,
                onTap: () => onSelect(ActivityType.cycling),
              ),
            ),
            Expanded(
              child: _GlassSegment(
                label: ActivityType.runWalk.label,
                icon: CupertinoIcons.person_alt,
                selected: selected == ActivityType.runWalk,
                onTap: () => onSelect(ActivityType.runWalk),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FullScreenCockpit extends StatelessWidget {
  const _FullScreenCockpit({required this.onFinish});

  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.transparent,
      child: GlassAmbientBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    BlocSelector<RideBloc, RideState, bool>(
                      selector: (state) => state.isMetric,
                      builder: (context, isMetric) => _UnitTogglePill(
                        isMetric: isMetric,
                        onToggle: () {
                          HapticFeedback.selectionClick();
                          context.read<RideBloc>().add(const RideUnitsToggled());
                        },
                      ),
                    ),
                    Semantics(
                      label: 'Exit full screen GPS mode',
                      button: true,
                      child: GlassSurface(
                        borderRadius: 999,
                        interactive: true,
                        child: CupertinoButton(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          minimumSize: const Size(44, 36),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            context.read<RideBloc>().add(const RideFullScreenToggled());
                          },
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(CupertinoIcons.fullscreen_exit, size: 16),
                              SizedBox(width: 6),
                              Text('Exit', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                BlocSelector<
                  RideBloc,
                  RideState,
                  ({
                    RideStatus status,
                    double speedMps,
                    double? accuracy,
                    bool isMetric,
                    bool isWeakSignal,
                  })
                >(
                  selector: (state) => (
                    status: state.status,
                    speedMps: state.currentSpeedMps,
                    accuracy: state.lastAccuracyMeters,
                    isMetric: state.isMetric,
                    isWeakSignal: state.isWeakSignal,
                  ),
                  builder: (context, data) => _SpeedHeroCard(
                    status: data.status,
                    speedMps: data.speedMps,
                    accuracyMeters: data.accuracy,
                    isMetric: data.isMetric,
                    isWeakSignal: data.isWeakSignal,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: BlocSelector<
                        RideBloc,
                        RideState,
                        ({double distanceMeters, bool isMetric})
                      >(
                        selector: (state) => (
                          distanceMeters: state.distanceMeters,
                          isMetric: state.isMetric,
                        ),
                        builder: (context, data) => _MetricTile(
                          icon: CupertinoIcons.map_pin_ellipse,
                          iconColor: CupertinoColors.systemBlue,
                          label: 'Distance',
                          value: RideUnits.distanceValue(
                            data.distanceMeters,
                            isMetric: data.isMetric,
                          ),
                          unit: RideUnits.distanceUnit(isMetric: data.isMetric),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: BlocSelector<RideBloc, RideState, Duration>(
                        selector: (state) => state.elapsedDuration,
                        builder: (context, duration) => _MetricTile(
                          icon: CupertinoIcons.timer,
                          iconColor: CupertinoColors.systemIndigo,
                          label: 'Duration',
                          value: RideUnits.formatDuration(duration),
                          unit: '',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: BlocSelector<RideBloc, RideState, List<TrackPoint>>(
                    selector: (state) => state.points,
                    builder: (context, points) => RouteCanvas(
                      points: points,
                      height: double.infinity,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                BlocSelector<RideBloc, RideState, ({RideStatus status, ActivityType activityType})>(
                  selector: (state) => (status: state.status, activityType: state.activityType),
                  builder: (context, data) => _RideControls(
                    status: data.status,
                    activityType: data.activityType,
                    onStart: () {
                      HapticFeedback.mediumImpact();
                      context.read<RideBloc>().add(const RideStarted());
                    },
                    onPause: () {
                      HapticFeedback.lightImpact();
                      context.read<RideBloc>().add(const RidePaused());
                    },
                    onResume: () {
                      HapticFeedback.mediumImpact();
                      context.read<RideBloc>().add(const RideResumed());
                    },
                    onFinish: onFinish,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassSegment extends StatelessWidget {
  const _GlassSegment({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final activeBg = CupertinoColors.systemBlue.resolveFrom(context);
    final contentColor = selected ? CupertinoColors.white : labelColor;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? activeBg.withValues(alpha: 0.85) : CupertinoColors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: contentColor),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: contentColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({
    required this.message,
    required this.onOpenSettings,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onOpenSettings;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final red = CupertinoColors.systemRed.resolveFrom(context);
    return GlassSurface(
      borderRadius: 16,
      tintColor: red.withValues(alpha: 0.14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Icon(CupertinoIcons.exclamationmark_triangle_fill, color: red, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: TextStyle(color: red, fontSize: 13, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 4),
                CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 32),
                  onPressed: onOpenSettings,
                  child: Text(
                    'Open Settings',
                    style: TextStyle(
                      color: red,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline,
                    ),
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
              onPressed: onDismiss,
              child: Icon(CupertinoIcons.xmark_circle_fill, color: red, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}
