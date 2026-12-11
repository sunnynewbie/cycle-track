import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import 'app_text.dart';

/// iOS 27 Liquid Glass surface powered by `liquid_glass_renderer`.
///
/// Set [interactive] to `true` for buttons, pills, and tappable cards to
/// enable [LiquidStretch] squash-and-stretch and [GlassGlow] touch highlights.
///
/// Use [fillColor] (not [tintColor] plus a separately-painted opaque overlay)
/// to color a glass button or chip: it paints a *translucent* wash inside the
/// glass so the refraction and backdrop blur underneath still show through,
/// the way a tinted iOS 26 glass control looks. [tintColor] alone is for the
/// very subtle appearance-level tint the renderer itself understands.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 20,
    this.padding,
    this.tintColor,
    this.fillColor,
    this.interactive = false,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? tintColor;
  final Color? fillColor;
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    final radius = BorderRadius.circular(borderRadius);
    Widget paddedChild =
        padding != null ? Padding(padding: padding!, child: child) : child;
    if (fillColor != null) {
      paddedChild = DecoratedBox(
        decoration: BoxDecoration(color: fillColor, borderRadius: radius),
        child: paddedChild,
      );
    }

    if (highContrast) {
      final bg = CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context);
      final border = CupertinoColors.label.resolveFrom(context);
      return Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
          border: Border.all(color: border.withValues(alpha: 0.45), width: 1.5),
        ),
        child: paddedChild,
      );
    }

    final brightness = CupertinoTheme.brightnessOf(context);
    final isDark = brightness == Brightness.dark;
    final settings = LiquidGlassSettings.ios27Regular(brightness: brightness);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final inner = interactive
        ? GlassGlow(
            glowColor: isDark ? const Color(0x3DFFFFFF) : const Color(0x4DFFFFFF),
            child: paddedChild,
          )
        : paddedChild;

    final glass = LiquidGlass.auto(
      shape: LiquidRoundedSuperellipse(borderRadius: borderRadius),
      settings: settings,
      appearance: tintColor != null
          ? (isDark
              ? LiquidGlassAppearance.ios27RegularDark(tint: tintColor!)
              : LiquidGlassAppearance.ios27RegularLight(tint: tintColor!))
          : null,
      child: inner,
    );

    final lifted = _GlassLift(borderRadius: radius, isDark: isDark, child: glass);

    if (!interactive) return lifted;

    final glowWrapped = GlassGlowLayer(child: lifted);
    if (reduceMotion) return glowWrapped;

    return LiquidStretch(
      interactionScale: 1.025,
      stretch: 0.3,
      child: glowWrapped,
    );
  }
}

/// A page route for screens built from [GlassSurface] / [GlassAmbientBackground].
///
/// [CupertinoPageRoute]'s default slide transition moves the whole page via a
/// [Transform], but the liquid-glass renderer's backdrop capture doesn't track
/// that transform mid-animation: only the portion of each glass card still
/// inside the old capture bounds gets blurred, and the rest paints as a flat,
/// shadowless black slab until the animation settles. A plain fade never
/// transforms the page, so the glass renders correctly for every frame.
class GlassPageRoute<T> extends PageRoute<T> {
  GlassPageRoute({required this.builder, super.settings});

  final WidgetBuilder builder;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 260);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return builder(context);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return FadeTransition(opacity: animation, child: child);
  }
}

/// Adds the soft ambient shadow and thin top specular highlight that real
/// iOS 26 Liquid Glass elements use to read as lifted, lit glass rather than
/// a flat panel.
class _GlassLift extends StatelessWidget {
  const _GlassLift({
    required this.child,
    required this.borderRadius,
    required this.isDark,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF000000).withValues(alpha: isDark ? 0.32 : 0.10),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          children: [
            child,
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 1.0,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        const Color(0xFFFFFFFF).withValues(alpha: 0.0),
                        const Color(0xFFFFFFFF).withValues(alpha: isDark ? 0.55 : 0.85),
                        const Color(0xFFFFFFFF).withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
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
            child: IgnorePointer(
              child: GlowOrb(
                size: 260,
                color: CupertinoColors.systemBlue.withValues(alpha: isDark ? 0.24 : 0.20),
              ),
            ),
          ),
          Positioned(
            bottom: 60,
            left: -70,
            child: IgnorePointer(
              child: GlowOrb(
                size: 240,
                color: CupertinoColors.systemTeal.withValues(alpha: isDark ? 0.18 : 0.16),
              ),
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

/// A soft radial-gradient circle used as ambient background decoration —
/// behind [GlassAmbientBackground]'s content and on the [ShareCardWidget]
/// share card, so both surfaces use the same glow rather than each painting
/// their own copy.
class GlowOrb extends StatelessWidget {
  const GlowOrb({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withValues(alpha: 0.0)],
        ),
      ),
    );
  }
}

/// One segment of a pill-shaped picker inside a [GlassSurface] — the
/// selected segment gets a solid blue background, the rest stay transparent.
/// Shared by the unit toggle, activity-type picker, and share-card format
/// picker so there is exactly one implementation of this look.
class GlassSegment extends StatelessWidget {
  const GlassSegment({
    super.key,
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
            AppText(label, role: AppTextRole.pill, color: contentColor),
          ],
        ),
      ),
    );
  }
}
