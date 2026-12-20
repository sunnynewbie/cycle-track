import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

/// Semantic color tokens resolved against the current [BuildContext]'s
/// brightness. Surfaces are solid so the app stays readable outdoors.
///
/// [accent] (electric lime) is a *fill*: put [onAccent] text on it. For lime
/// text, icons or lines on a normal surface use [accentText], which is a deep
/// lime in light mode because the bright one is unreadable on white.
class AppColors {
  const AppColors._();

  static const _background = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFF2F4EE),
    darkColor: Color(0xFF0B0C0B),
  );
  static const _surface = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFFFFFFF),
    darkColor: Color(0xFF181A18),
  );
  static const _surfaceRaised = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFE4E8DD),
    darkColor: Color(0xFF272A26),
  );
  static const _label = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF10130D),
    darkColor: Color(0xFFF5F7F2),
  );
  static const _secondaryLabel = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF575D52),
    darkColor: Color(0xFFA6ACA0),
  );
  static const _separator = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFDDE1D6),
    darkColor: Color(0xFF30332F),
  );
  static const _accent = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFB4F000),
    darkColor: Color(0xFFC6FF00),
  );
  static const _accentText = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF4A6B00),
    darkColor: Color(0xFFC6FF00),
  );
  static const _success = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF2E6B12),
    darkColor: Color(0xFFA5DB5C),
  );
  static const _warning = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF9A5200),
    darkColor: Color(0xFFFFB340),
  );
  static const _danger = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFC62828),
    darkColor: Color(0xFFFF6B5E),
  );
  static const _onDanger = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFFFFFFF),
    darkColor: Color(0xFF10130D),
  );
  static const _routeStart = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF86A82E),
    darkColor: Color(0xFF5F7F0A),
  );
  static const _routeEnd = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF2F4700),
    darkColor: Color(0xFFDDFF7A),
  );

  static const onAccent = Color(0xFF10130D);

  static const theme = CupertinoThemeData(
    primaryColor: _accentText,
    scaffoldBackgroundColor: _background,
  );

  static Color background(BuildContext context) => _background.resolveFrom(context);
  static Color surface(BuildContext context) => _surface.resolveFrom(context);

  /// Controls that sit on a surface: icon buttons, pickers, badges.
  static Color surfaceRaised(BuildContext context) => _surfaceRaised.resolveFrom(context);
  static Color label(BuildContext context) => _label.resolveFrom(context);
  static Color secondaryLabel(BuildContext context) => _secondaryLabel.resolveFrom(context);
  static Color separator(BuildContext context) => _separator.resolveFrom(context);
  static Color accent(BuildContext context) => _accent.resolveFrom(context);
  static Color accentText(BuildContext context) => _accentText.resolveFrom(context);
  static Color success(BuildContext context) => _success.resolveFrom(context);
  static Color warning(BuildContext context) => _warning.resolveFrom(context);
  static Color danger(BuildContext context) => _danger.resolveFrom(context);
  static Color onDanger(BuildContext context) => _onDanger.resolveFrom(context);
  static Color routeStart(BuildContext context) => _routeStart.resolveFrom(context);
  static Color routeEnd(BuildContext context) => _routeEnd.resolveFrom(context);

  static bool isDark(BuildContext context) =>
      CupertinoTheme.brightnessOf(context) == Brightness.dark;

  /// Status/navigation bar icons that contrast with [background].
  static SystemUiOverlayStyle systemOverlay(BuildContext context) {
    final icons = isDark(context) ? Brightness.light : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: const Color(0x00000000),
      statusBarIconBrightness: icons,
      statusBarBrightness: CupertinoTheme.brightnessOf(context),
      systemNavigationBarColor: const Color(0x00000000),
      systemNavigationBarIconBrightness: icons,
      // Otherwise Android paints its own light strip behind the buttons.
      systemNavigationBarContrastEnforced: false,
    );
  }
}
