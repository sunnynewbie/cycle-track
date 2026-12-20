import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/utils/ride_math.dart';
import '../../domain/entities/ride.dart';
import '../theme/app_colors.dart';
import 'ride_row.dart' show activityIcon;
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

/// What the card shows, mirroring Strava's share options: a route-first map
/// card, a stats-first card, or a background-less sticker that the rider can
/// drop on top of their own photo.
enum ShareCardStyle {
  map,
  stats,
  sticker;

  String get label => switch (this) {
        ShareCardStyle.map => 'Map',
        ShareCardStyle.stats => 'Stats',
        ShareCardStyle.sticker => 'Sticker',
      };

  /// A sticker is exported with a transparent background.
  bool get isTransparent => this == ShareCardStyle.sticker;
}

enum ShareCardTheme {
  dark,
  light;

  String get label => switch (this) {
        ShareCardTheme.dark => 'Dark',
        ShareCardTheme.light => 'Light',
      };
}

/// A stat the rider can show or hide on the card.
enum ShareStat {
  distance('Distance'),
  duration('Duration'),
  avgSpeed('Avg Speed'),
  elevation('Elevation'),
  calories('Calories');

  const ShareStat(this.label);

  final String label;

  String value(Ride ride, {required bool isMetric}) => switch (this) {
        ShareStat.distance =>
          '${RideUnits.distanceValue(ride.distanceMeters, isMetric: isMetric)} ${RideUnits.distanceUnit(isMetric: isMetric)}',
        ShareStat.duration => RideUnits.formatDuration(
            Duration(milliseconds: ride.durationMs),
          ),
        ShareStat.avgSpeed =>
          '${RideUnits.speedValue(ride.avgSpeedMps, isMetric: isMetric)} ${RideUnits.speedUnit(isMetric: isMetric)}',
        ShareStat.elevation =>
          '${RideUnits.elevationValue(ride.elevationGainMeters, isMetric: isMetric)} ${RideUnits.elevationUnit(isMetric: isMetric)}',
        ShareStat.calories => '${ride.caloriesKcal.round()} kcal',
      };
}

class _Palette {
  const _Palette({
    required this.background,
    required this.text,
    required this.muted,
    required this.panel,
    required this.panelBorder,
    required this.badge,
    required this.routeStart,
    required this.routeEnd,
  });

  final Color background;
  final Color text;
  final Color muted;
  final Color panel;
  final Color panelBorder;
  final Color badge;
  final Color routeStart;
  final Color routeEnd;

  static const dark = _Palette(
    background: Color(0xFF141617),
    text: CupertinoColors.white,
    muted: Color(0xB3FFFFFF),
    panel: Color(0x14FFFFFF),
    panelBorder: Color(0x26FFFFFF),
    badge: Color(0xFFFFC917),
    routeStart: Color(0xFFD6A20F),
    routeEnd: Color(0xFFFFE48C),
  );

  static const light = _Palette(
    background: Color(0xFFE7EAE4),
    text: Color(0xFF1D2022),
    muted: Color(0xB31D2022),
    panel: Color(0x0F1D2022),
    panelBorder: Color(0x1F1D2022),
    badge: Color(0xFFFFC917),
    routeStart: Color(0xFFBF8A00),
    routeEnd: Color(0xFF452F00),
  );

  static _Palette of(ShareCardTheme theme) =>
      theme == ShareCardTheme.dark ? dark : light;
}

/// A fixed-size, self-contained ride summary card for sharing to social
/// media — independent of the app's own light/dark theme and of
/// [CupertinoTheme], since it must look identical in the on-screen preview
/// and in the captured PNG. In [ShareCardStyle.sticker] mode nothing is
/// painted behind the content, so the PNG keeps its alpha channel.
class ShareCardWidget extends StatelessWidget {
  const ShareCardWidget({
    super.key,
    required this.ride,
    required this.points,
    required this.isMetric,
    required this.format,
    this.style = ShareCardStyle.map,
    this.theme = ShareCardTheme.dark,
    this.stats = const {
      ShareStat.distance,
      ShareStat.duration,
      ShareStat.avgSpeed,
    },
    this.background,
  });

  final Ride ride;
  final List<TrackPoint> points;
  final bool isMetric;
  final ShareCardFormat format;
  final ShareCardStyle style;
  final ShareCardTheme theme;
  final Set<ShareStat> stats;

  /// An optional photo (encoded image bytes) drawn behind the card, cropped
  /// to fill it. Ignored for stickers, which are always transparent. When a
  /// photo is present the dark palette is used so text stays legible.
  final Uint8List? background;

  static const double _hPadding = 56;
  static const double _bottomPadding = 48;
  static const double _roadHeight = 104;

  @override
  Widget build(BuildContext context) {
    final size = format.pixelSize;
    final isStory = format == ShareCardFormat.story;
    final transparent = style.isTransparent;
    final photo = transparent ? null : background;
    final palette =
        _Palette.of(photo != null ? ShareCardTheme.dark : theme);
    final selected = [
      for (final s in ShareStat.values)
        if (stats.contains(s)) s,
    ];
    final contentWidth = size.width - _hPadding * 2;

    final Widget body = switch (style) {
      ShareCardStyle.map => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: _Header(ride: ride, palette: palette)),
                _Watermark(palette: palette),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _RouteArea(points: points, palette: palette, framed: false),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (selected.contains(ShareStat.distance)) ...[
                  _DistanceStone(ride: ride, isMetric: isMetric),
                  const SizedBox(width: 48),
                ],
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: LayoutBuilder(
                      builder: (context, box) => _StatGrid(
                        ride: ride,
                        isMetric: isMetric,
                        // The distance is carved on the stone.
                        stats: [
                          for (final s in selected)
                            if (s != ShareStat.distance) s,
                        ],
                        palette: palette,
                        columns: 2,
                        contentWidth: box.maxWidth,
                        valueSize: 50,
                        rowGap: 24,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            // The stone stands on the road painted along the bottom edge.
            const SizedBox(height: _roadHeight - _bottomPadding),
          ],
        ),
      ShareCardStyle.stats => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Header(ride: ride, palette: palette),
            const SizedBox(height: 40),
            _StatGrid(
              ride: ride,
              isMetric: isMetric,
              stats: selected,
              palette: palette,
              columns: 2,
              contentWidth: contentWidth,
              valueSize: isStory ? 68 : 56,
              rowGap: isStory ? 40 : 28,
            ),
            const SizedBox(height: 32),
            Expanded(
              child: _RouteArea(
                points: points,
                palette: palette,
                framed: true,
              ),
            ),
            const SizedBox(height: 28),
            _Watermark(palette: palette),
          ],
        ),
      ShareCardStyle.sticker => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Header(ride: ride, palette: palette),
            const SizedBox(height: 24),
            Expanded(
              child: _RouteArea(
                points: points,
                palette: palette,
                framed: false,
              ),
            ),
            const SizedBox(height: 24),
            _StatGrid(
              ride: ride,
              isMetric: isMetric,
              stats: selected,
              palette: palette,
              columns: 2,
              contentWidth: contentWidth,
              valueSize: 52,
              rowGap: 24,
            ),
            const SizedBox(height: 28),
            _Watermark(palette: palette),
          ],
        ),
    };

    return SizedBox(
      width: size.width,
      height: size.height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: (transparent || photo != null) ? null : palette.background,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (photo != null) ...[
              Image.memory(photo, fit: BoxFit.cover, gaplessPlayback: true),
              // Darkens the photo so white text and the route stay readable.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x99000000), Color(0x59000000), Color(0xB3000000)],
                  ),
                ),
              ),
            ],
            if (style == ShareCardStyle.map)
              const Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  height: _roadHeight,
                  width: double.infinity,
                  child: CustomPaint(painter: _RoadsidePainter()),
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                _hPadding,
                isStory ? 96 : 64,
                _hPadding,
                _bottomPadding,
              ),
              child: body,
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.ride, required this.palette});

  final Ride ride;
  final _Palette palette;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: palette.badge,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            activityIcon(ride.activityType),
            color: AppColors.onAccent,
            size: 38,
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ride.activityType.label,
                style: TextStyle(
                  color: palette.text,
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _formatCardDate(ride.startedAtMs),
                style: TextStyle(color: palette.muted, fontSize: 26),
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
  const _RouteArea({
    required this.points,
    required this.palette,
    required this.framed,
  });

  final List<TrackPoint> points;
  final _Palette palette;

  /// Whether to draw the rounded translucent panel behind the route. The
  /// sticker style leaves it off so only the route line itself is opaque.
  final bool framed;

  @override
  Widget build(BuildContext context) {
    final content = points.length < 2
        ? Center(
            child: Icon(
              CupertinoIcons.location,
              color: palette.muted,
              size: 48,
            ),
          )
        : CustomPaint(
            painter: RoutePainter(
              points: points,
              startColor: palette.routeStart,
              endColor: palette.routeEnd,
              revisitGrid: RouteRevisitGrid(points),
              strokeScale: 2.5,
            ),
            child: const SizedBox.expand(),
          );

    if (!framed) return content;

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: palette.panel,
          border: Border.all(color: palette.panelBorder, width: 1),
        ),
        child: content,
      ),
    );
  }
}

/// A roadside distance stone with the ride's distance carved on it.
class _DistanceStone extends StatelessWidget {
  const _DistanceStone({required this.ride, required this.isMetric});

  final Ride ride;
  final bool isMetric;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 320,
      height: 320,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: AppColors.roadPaint,
        borderRadius: BorderRadius.vertical(top: Radius.elliptical(160, 120)),
      ),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: _RoadsidePainter.asphalt, width: 6),
        borderRadius: const BorderRadius.vertical(top: Radius.elliptical(160, 120)),
      ),
      child: Column(
        children: [
          Container(height: 116, color: AppColors.roadYellow),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    child: Text(
                      RideUnits.distanceValue(ride.distanceMeters, isMetric: isMetric),
                      maxLines: 1,
                      style: const TextStyle(
                        color: AppColors.onAccent,
                        fontSize: 100,
                        height: 1,
                        letterSpacing: -2,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Text(
                    RideUnits.distanceUnit(isMetric: isMetric),
                    style: const TextStyle(
                      color: AppColors.onAccent,
                      fontSize: 40,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A stretch of road along the card's bottom edge.
class _RoadsidePainter extends CustomPainter {
  const _RoadsidePainter();

  static const asphalt = Color(0xFF43494D);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = asphalt);
    final y = size.height / 2;
    for (var x = 20.0; x < size.width; x += 130) {
      canvas.drawRect(
        Rect.fromLTWH(x, y - 6, 80, 12),
        Paint()..color = AppColors.roadYellow,
      );
    }
  }

  @override
  bool shouldRepaint(_RoadsidePainter old) => false;
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({
    required this.ride,
    required this.isMetric,
    required this.stats,
    required this.palette,
    required this.columns,
    required this.contentWidth,
    required this.valueSize,
    required this.rowGap,
  });

  final Ride ride;
  final bool isMetric;
  final List<ShareStat> stats;
  final _Palette palette;
  final int columns;
  final double contentWidth;
  final double valueSize;
  final double rowGap;

  static const double _colGap = 24;

  @override
  Widget build(BuildContext context) {
    final tileWidth = (contentWidth - _colGap * (columns - 1)) / columns;
    return Wrap(
      spacing: _colGap,
      runSpacing: rowGap,
      children: [
        for (final stat in stats)
          SizedBox(
            width: tileWidth,
            child: _StatTile(
              label: stat.label,
              value: stat.value(ride, isMetric: isMetric),
              palette: palette,
              valueSize: valueSize,
            ),
          ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.palette,
    required this.valueSize,
  });

  final String label;
  final String value;
  final _Palette palette;
  final double valueSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: palette.text,
            fontSize: valueSize,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: palette.muted,
            fontSize: 28,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _Watermark extends StatelessWidget {
  const _Watermark({required this.palette});

  final _Palette palette;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: palette.badge,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(
            CupertinoIcons.bolt_fill,
            color: AppColors.onAccent,
            size: 16,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          'Cycle Track',
          style: TextStyle(
            color: palette.muted,
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
