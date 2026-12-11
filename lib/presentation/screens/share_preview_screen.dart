import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/ride.dart';
import '../../domain/repositories/ride_repository.dart';
import '../widgets/glass_surface.dart';
import '../widgets/share_card.dart';

/// Lets the rider preview the square and Story share-card layouts for a ride
/// and hand one to the OS share sheet (any social app, chat, etc). Captures
/// the on-screen [ShareCardWidget] via its [RepaintBoundary] to a PNG, then
/// hands it to the same native export pipeline GPX/TCX already use.
class SharePreviewScreen extends StatefulWidget {
  const SharePreviewScreen({
    super.key,
    required this.ride,
    required this.points,
    required this.isMetric,
  });

  final Ride ride;
  final List<TrackPoint> points;
  final bool isMetric;

  @override
  State<SharePreviewScreen> createState() => _SharePreviewScreenState();
}

class _SharePreviewScreenState extends State<SharePreviewScreen> {
  ShareCardFormat _format = ShareCardFormat.square;
  final _cardKey = GlobalKey();
  bool _capturing = false;

  Future<Uint8List?> _captureCard() async {
    final boundary =
        _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 1.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  Future<void> _onSharePressed() async {
    setState(() => _capturing = true);
    try {
      final bytes = await _captureCard();
      if (!mounted) return;
      if (bytes == null) {
        await _showMessage('Could not capture the share card.');
        return;
      }
      final slug = widget.ride.activityType.fileSlug;
      final fileName =
          'cycle_track_${slug}_${widget.ride.startedAtMs}_${_format.name}.png';
      await context.read<RideRepository>().shareImage(fileName, bytes);
    } catch (_) {
      if (mounted) await _showMessage('Could not share the card.');
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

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
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final navGlassColor = isDark
        ? const Color(0xFF0E1525).withValues(alpha: 0.72)
        : const Color(0xFFF2F6FC).withValues(alpha: 0.72);

    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.transparent,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: navGlassColor,
        border: null,
        middle: const Text('Share Card'),
      ),
      child: GlassAmbientBackground(
        child: SafeArea(
          child: Padding(
            // 110 bottom clears the floating tab bar, which stays on top of
            // routes pushed inside a tab (same inset as RideDetailScreen).
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
            child: Column(
              children: [
                _FormatPicker(
                  selected: _format,
                  onSelect: (f) => setState(() => _format = f),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: RepaintBoundary(
                        key: _cardKey,
                        child: ShareCardWidget(
                          ride: widget.ride,
                          points: widget.points,
                          isMetric: widget.isMetric,
                          format: _format,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: GlassSurface(
                    borderRadius: 999,
                    fillColor: CupertinoColors.systemBlue
                        .resolveFrom(context)
                        .withValues(alpha: isDark ? 0.55 : 0.42),
                    interactive: true,
                    child: CupertinoButton(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      borderRadius: BorderRadius.circular(999),
                      onPressed: _capturing ? null : _onSharePressed,
                      // The glass pill sizes itself to this child, so force
                      // full width (as the live-ride action buttons do) or it
                      // shrink-wraps to the label and renders as a small blob.
                      child: SizedBox(
                        width: double.infinity,
                        child: Center(
                          child: _capturing
                              ? const CupertinoActivityIndicator(
                                  color: CupertinoColors.white,
                                )
                              : const Text(
                                  'Share',
                                  style: TextStyle(
                                    color: CupertinoColors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ),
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

class _FormatPicker extends StatelessWidget {
  const _FormatPicker({required this.selected, required this.onSelect});

  final ShareCardFormat selected;
  final ValueChanged<ShareCardFormat> onSelect;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Share card format, currently ${selected.label}',
      child: GlassSurface(
        borderRadius: 999,
        padding: const EdgeInsets.all(3),
        interactive: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final format in ShareCardFormat.values)
              GlassSegment(
                label: format.label,
                selected: format == selected,
                onTap: () => onSelect(format),
              ),
          ],
        ),
      ),
    );
  }
}
