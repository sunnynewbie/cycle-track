import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

/// Semantic color tokens resolved against the current [BuildContext]'s
/// brightness. Surfaces are solid so the app stays readable outdoors.
///
/// [accent] (signal yellow) is a *fill*: put [onAccent] text on it. For yellow
/// text, icons or lines on a normal surface use [accentText], which is a deep
/// amber in light mode because the bright one is unreadable on pale grounds.
class AppColors {
  const AppColors._();

  static const _background = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFE7EAE4),
    darkColor: Color(0xFF141617),
  );
  static const _surface = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFF7F9F4),
    darkColor: Color(0xFF1F2325),
  );
  static const _surfaceRaised = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFD5DAD0),
    darkColor: Color(0xFF2E3437),
  );
  static const _label = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF1D2022),
    darkColor: Color(0xFFF4F5F1),
  );
  static const _secondaryLabel = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF4B5256),
    darkColor: Color(0xFFB0B7B8),
  );
  static const _separator = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFC3C9C0),
    darkColor: Color(0xFF33383B),
  );
  static const _accent = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFFFC917),
    darkColor: Color(0xFFFFC917),
  );
  static const _accentText = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF745000),
    darkColor: Color(0xFFFFC917),
  );
  static const _success = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF1F6B3A),
    darkColor: Color(0xFF7FD093),
  );
  static const _warning = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF8A4B00),
    darkColor: Color(0xFFFFB340),
  );
  static const _danger = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFB3261E),
    darkColor: Color(0xFFFF8A80),
  );
  static const _road = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF3A3F42),
    darkColor: Color(0xFF43494D),
  );
  static const _routeStart = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFBF8A00),
    darkColor: Color(0xFF8F6C0C),
  );
  static const _routeEnd = CupertinoDynamicColor.withBrightness(
    color: Color(0xFF452F00),
    darkColor: Color(0xFFFFE48C),
  );

  static const onAccent = Color(0xFF1D2022);

  /// A danger button's fill, which carries white text in both modes.
  /// [danger] is the red for text and icons on normal surfaces.
  static const dangerFill = Color(0xFFB3261E);
  static const onDanger = Color(0xFFFFFFFF);

  /// Road markings look the same day and night; only the asphalt changes.
  static const roadPaint = Color(0xFFFFFFFF);
  static const roadYellow = Color(0xFFFFC917);

  static const theme = CupertinoThemeData(
    primaryColor: _accentText,
    scaffoldBackgroundColor: _background,
    textTheme: CupertinoTextThemeData(
      primaryColor: _accentText,
      textStyle: TextStyle(
        inherit: false,
        fontFamily: 'Overpass',
        fontSize: 17,
        color: _label,
        decoration: TextDecoration.none,
      ),
    ),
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
  static Color road(BuildContext context) => _road.resolveFrom(context);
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
