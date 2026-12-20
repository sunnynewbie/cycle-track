import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../domain/entities/ride.dart';
import '../../domain/repositories/ride_repository.dart';
import '../theme/app_colors.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_segment.dart';
import '../widgets/screen_header.dart';
import '../widgets/share_card.dart';

/// Strava-style share screen: pick a Map, Stats or transparent Sticker card,
/// a Square or Story size, a light/dark theme and which stats to show, then
/// hand the PNG to the OS share sheet (any social app, chat, etc) or save it
/// to the gallery. Captures the on-screen [ShareCardWidget] via its
/// [RepaintBoundary], so what the rider previews is exactly what is exported.
class SharePreviewScreen extends StatefulWidget {
  const SharePreviewScreen({
    super.key,
    required this.ride,
    required this.points,
    required this.isMetric,
    this.pickPhoto = _pickPhotoFromGallery,
  });

  final Ride ride;
  final List<TrackPoint> points;
  final bool isMetric;

  /// Lets the rider choose a background photo. Injectable so tests don't need
  /// the platform gallery; returns null if the rider cancels.
  final Future<Uint8List?> Function() pickPhoto;

  @override
  State<SharePreviewScreen> createState() => _SharePreviewScreenState();
}

Future<Uint8List?> _pickPhotoFromGallery() async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 2160,
    maxHeight: 2160,
  );
  return file?.readAsBytes();
}

class _SharePreviewScreenState extends State<SharePreviewScreen> {
  ShareCardStyle _style = ShareCardStyle.map;
  ShareCardFormat _format = ShareCardFormat.square;
  ShareCardTheme _theme = ShareCardTheme.dark;
  Set<ShareStat> _stats = {
    ShareStat.distance,
    ShareStat.duration,
    ShareStat.avgSpeed,
  };
  final _cardKey = GlobalKey();
  bool _busy = false;
  Uint8List? _photo;

  Future<Uint8List?> _captureCard() async {
    final boundary =
        _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 1.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  String get _fileName {
    final slug = widget.ride.activityType.fileSlug;
    return 'cycle_track_${slug}_${widget.ride.startedAtMs}_${_style.name}_${_format.name}.png';
  }

  Future<void> _onPhotoPressed() async {
    if (_photo != null) {
      setState(() => _photo = null);
      return;
    }
    try {
      final bytes = await widget.pickPhoto();
      if (!mounted || bytes == null) return;
      setState(() => _photo = bytes);
    } catch (_) {
      if (mounted) await _showMessage('Could not open your photos.');
    }
  }

  void _toggleStat(ShareStat stat) {
    final next = {..._stats};
    if (!next.remove(stat)) next.add(stat);
    // Keep at least one stat on the card.
    if (next.isEmpty) return;
    setState(() => _stats = next);
  }

  Future<void> _run({
    required Future<void> Function(RideRepository repo, Uint8List bytes) action,
    required String failureMessage,
    String? successMessage,
  }) async {
    final repo = context.read<RideRepository>();
    setState(() => _busy = true);
    String? message;
    try {
      final bytes = await _captureCard();
      if (bytes == null) {
        message = 'Could not capture the share card.';
      } else {
        await action(repo, bytes);
        message = successMessage;
      }
    } on PlatformException catch (e) {
      message = e.message ?? failureMessage;
    } catch (_) {
      message = failureMessage;
    }
    if (!mounted) return;
    // Clear the busy spinner before any dialog so it isn't left animating
    // behind the alert.
    setState(() => _busy = false);
    if (message != null) await _showMessage(message);
  }

  Future<void> _onSharePressed() => _run(
        action: (repo, bytes) => repo.shareImage(_fileName, bytes),
        failureMessage: 'Could not share the card.',
      );

  Future<void> _onSavePressed() => _run(
        action: (repo, bytes) => repo.saveImage(_fileName, bytes),
        failureMessage: 'Could not save the card.',
        successMessage: 'Saved to your gallery.',
      );

  Future<void> _showMessage(String message) {
    return showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = _format.pixelSize;

    return CupertinoPageScaffold(
      resizeToAvoidBottomInset: false,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const ScreenHeader(title: 'Share Card', showBack: true),
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: SizedBox(
                    width: size.width,
                    height: size.height,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Drawn outside the RepaintBoundary so the
                        // exported sticker PNG stays transparent.
                        if (_style.isTransparent)
                          const CustomPaint(painter: _CheckerPainter()),
                        RepaintBoundary(
                          key: _cardKey,
                          child: ShareCardWidget(
                            ride: widget.ride,
                            points: widget.points,
                            isMetric: widget.isMetric,
                            format: _format,
                            style: _style,
                            theme: _theme,
                            stats: _stats,
                            background: _photo,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _OptionRow(
              children: [
                AppSegmentedControl<ShareCardStyle>(
                  semanticsLabel: 'Card style',
                  values: ShareCardStyle.values,
                  selected: _style,
                  labelOf: (v) => v.label,
                  onSelect: (v) => setState(() => _style = v),
                ),
                // Stickers are transparent by design, so no photo for them.
                if (!_style.isTransparent)
                  AppCard(
                    borderRadius: 14,
                    padding: const EdgeInsets.all(3),
                    color: AppColors.surfaceRaised(context),
                    child: AppSegment(
                      label: _photo == null ? 'Add photo' : 'Remove photo',
                      icon: _photo == null
                          ? CupertinoIcons.photo
                          : CupertinoIcons.xmark_circle,
                      selected: _photo != null,
                      onTap: _onPhotoPressed,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _OptionRow(
              children: [
                AppSegmentedControl<ShareCardFormat>(
                  semanticsLabel: 'Card size',
                  values: ShareCardFormat.values,
                  selected: _format,
                  labelOf: (v) => v.label,
                  onSelect: (v) => setState(() => _format = v),
                ),
                // A photo always uses the dark look, so the theme choice
                // only applies without one.
                if (_photo == null || _style.isTransparent)
                  AppSegmentedControl<ShareCardTheme>(
                    semanticsLabel: 'Card theme',
                    values: ShareCardTheme.values,
                    selected: _theme,
                    labelOf: (v) => v.label,
                    onSelect: (v) => setState(() => _theme = v),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _OptionRow(
              children: [
                for (final stat in ShareStat.values)
                  AppCard(
                    borderRadius: 14,
                    padding: const EdgeInsets.all(3),
                    color: AppColors.surfaceRaised(context),
                    child: AppSegment(
                      label: stat.label,
                      selected: _stats.contains(stat),
                      onTap: () => _toggleStat(stat),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: AppButton(
                      label: 'Share',
                      busy: _busy,
                      onPressed: _busy ? null : _onSharePressed,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: AppButton(
                      label: 'Save',
                      kind: AppButtonKind.neutral,
                      onPressed: _busy ? null : _onSavePressed,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One line of options that scrolls sideways when it doesn't fit, so the
/// card preview above keeps its height.
class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(spacing: 8, children: children),
      ),
    );
  }
}

/// Grey/white checkerboard shown behind a transparent sticker in the preview
/// so the rider can see which parts of the card are see-through.
class _CheckerPainter extends CustomPainter {
  const _CheckerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 40.0;
    final light = Paint()..color = const Color(0xFFE9EDF3);
    final dark = Paint()..color = const Color(0xFFCBD2DC);
    for (var y = 0; y * cell < size.height; y++) {
      for (var x = 0; x * cell < size.width; x++) {
        canvas.drawRect(
          Rect.fromLTWH(x * cell, y * cell, cell, cell),
          (x + y).isEven ? light : dark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
