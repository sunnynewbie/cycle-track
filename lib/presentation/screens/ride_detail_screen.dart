import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/utils/gpx_exporter.dart';
import '../../core/utils/ride_math.dart';
import '../../core/utils/tcx_exporter.dart';
import '../../domain/entities/ride.dart';
import '../../domain/repositories/ride_repository.dart';
import '../bloc/history/history_bloc.dart';
import '../bloc/history/history_event.dart';
import '../bloc/ride/ride_bloc.dart';
import '../theme/app_colors.dart';
import '../widgets/app_text.dart';
import '../widgets/effort_timeline.dart';
import '../widgets/glass_list_row.dart';
import '../widgets/glass_surface.dart';
import '../widgets/route_canvas.dart';
import 'share_preview_screen.dart';

class RideDetailScreen extends StatefulWidget {
  const RideDetailScreen({super.key, required this.ride});

  final Ride ride;

  @override
  State<RideDetailScreen> createState() => _RideDetailScreenState();
}

class _RideDetailScreenState extends State<RideDetailScreen> {
  List<TrackPoint> _points = [];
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
        GlassPageRoute(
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

  String _formatFullDate(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} $h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final isMetric = context.select<RideBloc, bool>((bloc) => bloc.state.isMetric);
    final navGlassColor = AppColors.navGlass(context);

    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.transparent,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: navGlassColor,
        border: null,
        middle: Text(
          widget.ride.activityType.label,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: 'Export ride as GPX',
              button: true,
              child: GlassSurface(
                borderRadius: 999,
                interactive: true,
                child: CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(36, 36),
                  onPressed: _loading ? null : _pickExportFormat,
                  child: const Icon(CupertinoIcons.share, size: 18),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              label: 'Delete ride',
              button: true,
              child: GlassSurface(
                borderRadius: 999,
                interactive: true,
                child: CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(36, 36),
                  onPressed: _deleteRide,
                  child: const Icon(
                    CupertinoIcons.delete,
                    color: CupertinoColors.systemRed,
                    size: 18,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      child: GlassAmbientBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
            children: [
              _loading
                  ? const GlassSurface(
                      borderRadius: 22,
                      child: SizedBox(
                        height: 220,
                        child: Center(child: CupertinoActivityIndicator()),
                      ),
                    )
                  : RouteCanvas(
                      points: _points,
                      height: 220,
                      emptyLabel: 'No GPS route recorded for this ride',
                    ),
              const SizedBox(height: 16),
              GlassSurface(
                borderRadius: 22,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Column(
                  children: [
                    _detailRow(context, 'Distance',
                        '${RideUnits.distanceValue(ride.distanceMeters, isMetric: isMetric)} ${RideUnits.distanceUnit(isMetric: isMetric)}'),
                    _detailRow(
                      context,
                      'Duration',
                      RideUnits.formatDuration(Duration(milliseconds: ride.durationMs)),
                    ),
                    _detailRow(context, 'Average Speed',
                        '${RideUnits.speedValue(ride.avgSpeedMps, isMetric: isMetric)} ${RideUnits.speedUnit(isMetric: isMetric)}'),
                    _detailRow(context, 'Moving Avg Speed',
                        '${RideUnits.speedValue(ride.movingAvgSpeedMps, isMetric: isMetric)} ${RideUnits.speedUnit(isMetric: isMetric)}'),
                    _detailRow(context, 'Max Speed',
                        '${RideUnits.speedValue(ride.maxSpeedMps, isMetric: isMetric)} ${RideUnits.speedUnit(isMetric: isMetric)}'),
                    _detailRow(context, 'Elevation Gain',
                        '${RideUnits.elevationValue(ride.elevationGainMeters, isMetric: isMetric)} ${RideUnits.elevationUnit(isMetric: isMetric)}'),
                    _detailRow(context, 'Elevation Loss',
                        '${RideUnits.elevationValue(ride.elevationLossMeters, isMetric: isMetric)} ${RideUnits.elevationUnit(isMetric: isMetric)}'),
                    _detailRow(context, 'Calories', '${ride.caloriesKcal.round()} kcal',
                        showDivider: false),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              EffortTimeline(
                points: _points,
                riderWeightKg: _riderWeightKg,
                activityType: ride.activityType,
              ),
              const SizedBox(height: 14),
              GlassSurface(
                borderRadius: 22,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Column(
                  children: [
                    _detailRow(context, 'Started', _formatFullDate(ride.startedAtMs)),
                    _detailRow(context, 'GPS Samples', '${_points.length}', showDivider: false),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A label/value row using the shared [GlassListRow], styled and spoken
/// exactly as this screen's rows always have been.
Widget _detailRow(
  BuildContext context,
  String label,
  String value, {
  bool showDivider = true,
}) {
  return GlassListRow(
    title: label,
    semanticLabel: '$label: $value',
    showDivider: showDivider,
    trailing: AppText(value, role: AppTextRole.detailValue, textAlign: TextAlign.end),
  );
}
