import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

/// iOS 27 Liquid Glass surface powered by `liquid_glass_renderer`.
///
/// Set [interactive] to `true` for buttons, pills, and tappable cards to
/// enable [LiquidStretch] squash-and-stretch and [GlassGlow] touch highlights.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 24,
    this.padding,
    this.tintColor,
    this.interactive = false,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? tintColor;
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    final paddedChild =
        padding != null ? Padding(padding: padding!, child: child) : child;

    if (highContrast) {
      final bg = CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context);
      final border = CupertinoColors.label.resolveFrom(context);
      return Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: border.withValues(alpha: 0.45), width: 1.5),
        ),
        child: paddedChild,
      );
    }

    final brightness = CupertinoTheme.brightnessOf(context);
    final settings = LiquidGlassSettings.ios27Regular(brightness: brightness);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final inner = interactive
        ? GlassGlow(
            glowColor: brightness == Brightness.dark
                ? const Color(0x3DFFFFFF)
                : const Color(0x4DFFFFFF),
            child: paddedChild,
          )
        : paddedChild;

    final glass = LiquidGlass.auto(
      shape: LiquidRoundedSuperellipse(borderRadius: borderRadius),
      settings: settings,
      appearance: tintColor != null
          ? (brightness == Brightness.dark
              ? LiquidGlassAppearance.ios27RegularDark(tint: tintColor!)
              : LiquidGlassAppearance.ios27RegularLight(tint: tintColor!))
          : null,
      child: inner,
    );

    if (!interactive) return glass;

    final glowWrapped = GlassGlowLayer(child: glass);
    if (reduceMotion) return glowWrapped;

    return LiquidStretch(
      interactionScale: 1.04,
      stretch: 0.45,
      child: glowWrapped,
    );
  }
}

/// Ambient gradient backdrop paired with a shared [LiquidGlassLayer] so every
/// [GlassSurface] below refracts the same backdrop sample.
class GlassAmbientBackground extends StatelessWidget {
  const GlassAmbientBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final brightness = CupertinoTheme.brightnessOf(context);
    final isDark = brightness == Brightness.dark;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [
                  Color(0xFF0A1020),
                  Color(0xFF0B1726),
                  Color(0xFF10131C),
                ]
              : const [
                  Color(0xFFEAF2FF),
                  Color(0xFFF2F6FC),
                  Color(0xFFE6F4F1),
                ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -80,
            right: -60,
            child: _GlowOrb(
              size: 260,
              color: CupertinoColors.systemBlue.withValues(alpha: isDark ? 0.24 : 0.20),
            ),
          ),
          Positioned(
            bottom: 60,
            left: -70,
            child: _GlowOrb(
              size: 240,
              color: CupertinoColors.systemTeal.withValues(alpha: isDark ? 0.18 : 0.16),
            ),
          ),
          LiquidGlassLayer(
            useBackdropGroup: BackdropGroup.of(context) != null,
            settings: LiquidGlassSettings.ios27Regular(brightness: brightness),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  const _GlowOrb({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0.0)],
          ),
        ),
      ),
    );
  }
}
