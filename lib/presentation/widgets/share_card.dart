import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/utils/ride_math.dart';
import '../../domain/entities/activity_type.dart';
import '../../domain/entities/ride.dart';
import 'glass_surface.dart';
import 'route_canvas.dart';

/// The two share-card shapes offered to the rider, matching the aspect
/// ratios the social apps riders actually paste these into expect: a square
/// for a feed post/chat, a tall card for a Story.
enum ShareCardFormat {
  square(Size(1080, 1080)),
  story(Size(1080, 1920));

  const ShareCardFormat(this.pixelSize);

  /// The card's native render resolution. [ShareCardWidget] always lays out
  /// at exactly this size (via a [SizedBox] ancestor), so the captured PNG's
  /// pixel dimensions are deterministic regardless of the device screen the
  /// preview is shown on.
  final Size pixelSize;

  String get label => switch (this) {
        ShareCardFormat.square => 'Square',
        ShareCardFormat.story => 'Story',
      };
}

/// A fixed-size, self-contained ride summary card for sharing to social
/// media — independent of the app's own light/dark theme (always dark, like
/// Strava's share cards) and of [CupertinoTheme], since it must look
/// identical in the on-screen preview and in the captured PNG.
class ShareCardWidget extends StatelessWidget {
  const ShareCardWidget({
    super.key,
    required this.ride,
    required this.points,
    required this.isMetric,
    required this.format,
  });

  final Ride ride;
  final List<TrackPoint> points;
  final bool isMetric;
  final ShareCardFormat format;

  @override
  Widget build(BuildContext context) {
    final size = format.pixelSize;
    final isStory = format == ShareCardFormat.story;
    final routeHeight = isStory ? 640.0 : 420.0;

    return SizedBox(
      width: size.width,
      height: size.height,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0A1020),
              Color(0xFF0B1726),
              Color(0xFF10131C),
            ],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned(
              top: -90,
              right: -70,
              child: GlowOrb(size: 340, color: Color(0x3D2F82FF)),
            ),
            const Positioned(
              bottom: 40,
              left: -90,
              child: GlowOrb(size: 300, color: Color(0x2E36C2C2)),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(56, isStory ? 96 : 64, 56, 48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Header(ride: ride),
                  const SizedBox(height: 36),
                  _RouteArea(points: points, height: routeHeight),
                  const SizedBox(height: 36),
                  _StatGrid(ride: ride, isMetric: isMetric),
                  const Spacer(),
                  const _Watermark(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.ride});

  final Ride ride;

  @override
  Widget build(BuildContext context) {
    final icon = ride.activityType == ActivityType.cycling
        ? CupertinoIcons.gauge
        : CupertinoIcons.person_alt;
    return Row(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: const Color(0x332F82FF),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0x4DFFFFFF), width: 1),
          ),
          child: Icon(icon, color: CupertinoColors.white, size: 30),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ride.activityType.label,
                style: const TextStyle(
                  color: CupertinoColors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _formatCardDate(ride.startedAtMs),
                style: const TextStyle(
                  color: Color(0xB3FFFFFF),
                  fontSize: 20,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _formatCardDate(int ms) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final dt = DateTime.fromMillisecondsSinceEpoch(ms);
  final h = dt.hour.toString().padLeft(2, '0');
  final m = dt.minute.toString().padLeft(2, '0');
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year} • $h:$m';
}

class _RouteArea extends StatelessWidget {
  const _RouteArea({required this.points, required this.height});

  final List<TrackPoint> points;
  final double height;

  @override
  Widget build(BuildContext context) {
    final content = points.length < 2
        ? const Center(
            child: Icon(
              CupertinoIcons.location,
              color: Color(0x80FFFFFF),
              size: 48,
            ),
          )
        : CustomPaint(
            painter: RoutePainter(
              points: points,
              startColor: CupertinoColors.systemBlue,
              endColor: CupertinoColors.systemPink,
              revisitGrid: RouteRevisitGrid(points),
            ),
            child: const SizedBox.expand(),
          );

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Container(
        height: height,
        width: double.infinity,
        decoration: BoxDecoration(
          color: const Color(0x14FFFFFF),
          border: Border.all(color: const Color(0x26FFFFFF), width: 1),
        ),
        child: content,
      ),
    );
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.ride, required this.isMetric});

  final Ride ride;
  final bool isMetric;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StatTile(
                label: 'Distance',
                value:
                    '${RideUnits.distanceValue(ride.distanceMeters, isMetric: isMetric)} ${RideUnits.distanceUnit(isMetric: isMetric)}',
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: _StatTile(
                label: 'Duration',
                value: RideUnits.formatDuration(
                  Duration(milliseconds: ride.durationMs),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                label: 'Avg Speed',
                value:
                    '${RideUnits.speedValue(ride.avgSpeedMps, isMetric: isMetric)} ${RideUnits.speedUnit(isMetric: isMetric)}',
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: _StatTile(
                label: 'Elevation Gain',
                value:
                    '${RideUnits.elevationValue(ride.elevationGainMeters, isMetric: isMetric)} ${RideUnits.elevationUnit(isMetric: isMetric)}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                label: 'Calories',
                value: '${ride.caloriesKcal.round()} kcal',
              ),
            ),
            const SizedBox(width: 24),
            const Expanded(child: SizedBox.shrink()),
          ],
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            color: CupertinoColors.white,
            fontSize: 34,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            color: Color(0x99FFFFFF),
            fontSize: 15,
            letterSpacing: 0.6,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _Watermark extends StatelessWidget {
  const _Watermark();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: const Color(0x332F82FF),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(
            CupertinoIcons.bolt_fill,
            color: Color(0xCCFFFFFF),
            size: 16,
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'Cycle Track',
          style: TextStyle(
            color: Color(0xB3FFFFFF),
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
