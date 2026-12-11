import 'dart:typed_data';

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
    required this.gradient,
    required this.text,
    required this.muted,
    required this.panel,
    required this.panelBorder,
    required this.badge,
    required this.orbA,
    required this.orbB,
  });

  final List<Color> gradient;
  final Color text;
  final Color muted;
  final Color panel;
  final Color panelBorder;
  final Color badge;
  final Color orbA;
  final Color orbB;

  static const dark = _Palette(
    gradient: [Color(0xFF0A1020), Color(0xFF0B1726), Color(0xFF10131C)],
    text: CupertinoColors.white,
    muted: Color(0x99FFFFFF),
    panel: Color(0x14FFFFFF),
    panelBorder: Color(0x26FFFFFF),
    badge: Color(0x332F82FF),
    orbA: Color(0x3D2F82FF),
    orbB: Color(0x2E36C2C2),
  );

  static const light = _Palette(
    gradient: [Color(0xFFF7FAFF), Color(0xFFEAF2FC), Color(0xFFF4F7FB)],
    text: Color(0xFF0B1220),
    muted: Color(0x990B1220),
    panel: Color(0x0F0B1220),
    panelBorder: Color(0x1F0B1220),
    badge: Color(0x262F82FF),
    orbA: Color(0x332F82FF),
    orbB: Color(0x2636C2C2),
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
            _Header(ride: ride, palette: palette),
            const SizedBox(height: 32),
            Expanded(
              child: _RouteArea(
                points: points,
                palette: palette,
                framed: true,
              ),
            ),
            const SizedBox(height: 32),
            _StatGrid(
              ride: ride,
              isMetric: isMetric,
              stats: selected,
              palette: palette,
              columns: selected.length.clamp(1, 3),
              contentWidth: contentWidth,
              valueSize: 38,
              rowGap: 20,
            ),
            const SizedBox(height: 28),
            _Watermark(palette: palette),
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
          gradient: (transparent || photo != null)
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: palette.gradient,
                ),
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
            ] else if (!transparent) ...[
              Positioned(
                top: -90,
                right: -70,
                child: GlowOrb(size: 340, color: palette.orbA),
              ),
              Positioned(
                bottom: 40,
                left: -90,
                child: GlowOrb(size: 300, color: palette.orbB),
              ),
            ],
            Padding(
              padding: EdgeInsets.fromLTRB(
                _hPadding,
                isStory ? 96 : 64,
                _hPadding,
                48,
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
    final icon = ride.activityType == ActivityType.cycling
        ? CupertinoIcons.gauge
        : CupertinoIcons.person_alt;
    return Row(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: palette.badge,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.panelBorder, width: 1),
          ),
          child: Icon(icon, color: palette.text, size: 30),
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
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _formatCardDate(ride.startedAtMs),
                style: TextStyle(color: palette.muted, fontSize: 20),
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
              startColor: CupertinoColors.systemBlue,
              endColor: CupertinoColors.systemPink,
              revisitGrid: RouteRevisitGrid(points),
            ),
            child: const SizedBox.expand(),
          );

    if (!framed) return content;

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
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
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label.toUpperCase(),
          style: TextStyle(
            color: palette.muted,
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
  const _Watermark({required this.palette});

  final _Palette palette;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: palette.badge,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            CupertinoIcons.bolt_fill,
            color: palette.text.withValues(alpha: 0.8),
            size: 16,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          'Cycle Track',
          style: TextStyle(
            color: palette.muted,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
