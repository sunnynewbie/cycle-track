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
import '../widgets/effort_timeline.dart';
import '../widgets/glass_surface.dart';
import '../widgets/route_canvas.dart';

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
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (format == null || !mounted) return;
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
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final navGlassColor = isDark
        ? const Color(0xFF0E1525).withValues(alpha: 0.72)
        : const Color(0xFFF2F6FC).withValues(alpha: 0.72);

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
                    _DetailRow(
                      label: 'Distance',
                      value:
                          '${RideUnits.distanceValue(ride.distanceMeters, isMetric: isMetric)} ${RideUnits.distanceUnit(isMetric: isMetric)}',
                    ),
                    _DetailRow(
                      label: 'Duration',
                      value: RideUnits.formatDuration(
                        Duration(milliseconds: ride.durationMs),
                      ),
                    ),
                    _DetailRow(
                      label: 'Average Speed',
                      value:
                          '${RideUnits.speedValue(ride.avgSpeedMps, isMetric: isMetric)} ${RideUnits.speedUnit(isMetric: isMetric)}',
                    ),
                    _DetailRow(
                      label: 'Moving Avg Speed',
                      value:
                          '${RideUnits.speedValue(ride.movingAvgSpeedMps, isMetric: isMetric)} ${RideUnits.speedUnit(isMetric: isMetric)}',
                    ),
                    _DetailRow(
                      label: 'Max Speed',
                      value:
                          '${RideUnits.speedValue(ride.maxSpeedMps, isMetric: isMetric)} ${RideUnits.speedUnit(isMetric: isMetric)}',
                    ),
                    _DetailRow(
                      label: 'Elevation Gain',
                      value:
                          '${RideUnits.elevationValue(ride.elevationGainMeters, isMetric: isMetric)} ${RideUnits.elevationUnit(isMetric: isMetric)}',
                    ),
                    _DetailRow(
                      label: 'Elevation Loss',
                      value:
                          '${RideUnits.elevationValue(ride.elevationLossMeters, isMetric: isMetric)} ${RideUnits.elevationUnit(isMetric: isMetric)}',
                    ),
                    _DetailRow(
                      label: 'Calories',
                      value: '${ride.caloriesKcal.round()} kcal',
                      showDivider: false,
                    ),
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
                    _DetailRow(
                      label: 'Started',
                      value: _formatFullDate(ride.startedAtMs),
                    ),
                    _DetailRow(
                      label: 'GPS Samples',
                      value: '${_points.length}',
                      showDivider: false,
                    ),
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

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.showDivider = true,
  });

  final String label;
  final String value;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final valueColor = CupertinoColors.secondaryLabel.resolveFrom(context);
    final dividerColor = CupertinoColors.separator.resolveFrom(context);

    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(label, style: TextStyle(fontSize: 16, color: labelColor)),
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: valueColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (showDivider)
            Container(
              height: 0.5,
              color: dividerColor.withValues(alpha: 0.35),
            ),
        ],
      ),
    );
  }
}
