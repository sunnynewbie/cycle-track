import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/utils/gpx_exporter.dart';
import '../../core/utils/hill_samples.dart';
import '../../core/utils/ride_math.dart';
import '../../core/utils/tcx_exporter.dart';
import '../../domain/entities/ride.dart';
import '../../domain/repositories/ride_repository.dart';
import '../bloc/history/history_bloc.dart';
import '../bloc/history/history_event.dart';
import '../bloc/ride/ride_bloc.dart';
import '../theme/app_colors.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_text.dart';
import '../widgets/effort_timeline.dart';
import '../widgets/hill_profile.dart';
import '../widgets/ride_row.dart' show formatRideDate;
import '../widgets/route_canvas.dart';
import '../widgets/screen_header.dart';
import '../widgets/stat_row.dart';
import 'share_preview_screen.dart';

class RideDetailScreen extends StatefulWidget {
  const RideDetailScreen({super.key, required this.ride});

  final Ride ride;

  @override
  State<RideDetailScreen> createState() => _RideDetailScreenState();
}

class _RideDetailScreenState extends State<RideDetailScreen> {
  List<TrackPoint> _points = [];
  List<HillSample> _hills = [];
  List<EffortSample> _effort = [];
  int? _selectedHill;
  double _riderWeightKg = 75.0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadPoints();
  }

  Future<void> _loadPoints() async {
    final repo = context.read<RideRepository>();
    try {
      _riderWeightKg = await repo.getRiderWeightKg();
    } catch (_) {
      // Keep the default rider weight if settings read fails.
    }
    if (widget.ride.id == null) {
      if (!mounted) return;
      setState(() => _loading = false);
      return;
    }
    try {
      final pts = await repo.getRidePoints(widget.ride.id!);
      if (!mounted) return;
      setState(() {
        _points = pts;
        // Worked out once, so dragging along the hills stays smooth.
        _hills = hillSamples(pts, totalDistanceM: widget.ride.distanceMeters);
        _effort = smoothEffort(
          effortSegments(pts, _riderWeightKg, activityType: widget.ride.activityType),
        );
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _pickExportFormat() async {
    final format = await showCupertinoModalPopup<String>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: const Text('Export Ride'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(ctx).pop('gpx'),
            child: const Text('GPX (route only)'),
          ),
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(ctx).pop('tcx'),
            child: const Text('TCX (route + lap stats)'),
          ),
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(ctx).pop('share_card'),
            child: const Text('Share Card (social media)'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (format == null || !mounted) return;
    if (format == 'share_card') {
      final isMetric = context.read<RideBloc>().state.isMetric;
      await Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          builder: (_) => SharePreviewScreen(
            ride: widget.ride,
            points: _points,
            isMetric: isMetric,
          ),
        ),
      );
      return;
    }
    await _export(format);
  }

  Future<void> _export(String format) async {
    try {
      final String content;
      final String fileName;
      final String mimeType;
      final activitySlug = widget.ride.activityType.fileSlug;
      if (format == 'tcx') {
        content = buildTcxXml(widget.ride, _points);
        fileName = 'cycle_track_${activitySlug}_${widget.ride.startedAtMs}.tcx';
        mimeType = 'application/vnd.garmin.tcx+xml';
      } else {
        content = buildGpxXml(widget.ride, _points);
        fileName = 'cycle_track_${activitySlug}_${widget.ride.startedAtMs}.gpx';
        mimeType = 'application/gpx+xml';
      }
      await context.read<RideRepository>().shareGpx(fileName, content, mimeType: mimeType);
    } catch (e) {
      if (!mounted) return;
      await showCupertinoDialog<void>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: const Text('Export Failed'),
          content: Text('Could not export ride file: $e'),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _deleteRide() async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Delete Ride?'),
        content: const Text('This ride and its GPS points will be permanently removed.'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && widget.ride.id != null && mounted) {
      context.read<HistoryBloc>().add(HistoryRideDeleted(widget.ride.id!));
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final isMetric = context.select<RideBloc, bool>((bloc) => bloc.state.isMetric);

    final speedUnit = RideUnits.speedUnit(isMetric: isMetric);
    final elevationUnit = RideUnits.elevationUnit(isMetric: isMetric);
    String speed(double mps) => RideUnits.speedValue(mps, isMetric: isMetric);
    String elevation(double m) => RideUnits.elevationValue(m, isMetric: isMetric);
    final distance = RideUnits.distanceValue(ride.distanceMeters, isMetric: isMetric);
    final distanceUnit = RideUnits.distanceUnit(isMetric: isMetric);

    final rows = [
      StatRow(
        label: 'Time',
        value: RideUnits.formatDuration(Duration(milliseconds: ride.durationMs)),
      ),
      StatRow(
        label: 'Average speed',
        value: speed(ride.avgSpeedMps),
        unit: speedUnit,
      ),
      StatRow(
        label: 'Moving average',
        value: speed(ride.movingAvgSpeedMps),
        unit: speedUnit,
      ),
      StatRow(label: 'Max speed', value: speed(ride.maxSpeedMps), unit: speedUnit),
      StatRow(
        label: 'Climbed',
        value: elevation(ride.elevationGainMeters),
        unit: elevationUnit,
      ),
      StatRow(
        label: 'Descended',
        value: elevation(ride.elevationLossMeters),
        unit: elevationUnit,
      ),
      StatRow(label: 'Calories', value: '${ride.caloriesKcal.round()}', unit: 'kcal'),
      StatRow(label: 'GPS samples', value: '${_points.length}'),
    ];

    return CupertinoPageScaffold(
      child: Column(
        children: [
          ScreenHeader(
            title: ride.activityType.label,
            subtitle: AppText(
              formatRideDate(ride.startedAtMs),
              role: AppTextRole.caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            showBack: true,
            actions: [
              AppIconButton(
                icon: CupertinoIcons.share,
                semanticLabel: 'Share or export ride',
                onPressed: _loading ? null : _pickExportFormat,
              ),
              AppIconButton(
                icon: CupertinoIcons.delete,
                semanticLabel: 'Delete ride',
                color: AppColors.danger(context),
                onPressed: _deleteRide,
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Semantics(
                  label: 'Distance: $distance $distanceUnit',
                  excludeSemantics: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        AppText(distance, role: AppTextRole.weekValue),
                        const SizedBox(width: 8),
                        AppText(distanceUnit, role: AppTextRole.heroUnit),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _loading
                    ? const AppCard(
                        child: SizedBox(
                          height: 240,
                          child: Center(child: CupertinoActivityIndicator()),
                        ),
                      )
                    : RouteCanvas(
                        points: _points,
                        height: 240,
                        emptyLabel: 'No GPS route recorded for this ride',
                        marker: _selectedHill == null
                            ? null
                            : _hills[_selectedHill!].point,
                      ),
                if (_hills.length > 1) ...[
                  const SizedBox(height: 12),
                  HillProfile(
                    samples: _hills,
                    effort: _effort,
                    totalDistanceM: ride.distanceMeters,
                    isMetric: isMetric,
                    selected: _selectedHill,
                    onSelect: (index) => setState(() => _selectedHill = index),
                  ),
                ],
                const SizedBox(height: 8),
                ...rows,
                const SizedBox(height: 20),
                EffortTimeline(
                  points: _points,
                  riderWeightKg: _riderWeightKg,
                  activityType: ride.activityType,
                  showChart: false,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
