import 'package:cupertino_ui/cupertino_ui.dart';

/// Semantic color tokens resolved against the current [BuildContext]'s
/// brightness, so every screen asks for "the label color" or "the glass nav
/// background" instead of each re-deriving the same
/// `CupertinoColors.x.resolveFrom(context)` call or, for [navGlass], the same
/// hand-rolled light/dark `Color(0x...)` pair.
class AppColors {
  const AppColors._();

  static Color label(BuildContext context) => CupertinoColors.label.resolveFrom(context);

  static Color secondaryLabel(BuildContext context) =>
      CupertinoColors.secondaryLabel.resolveFrom(context);

  static Color tertiaryLabel(BuildContext context) =>
      CupertinoColors.tertiaryLabel.resolveFrom(context);

  static Color separator(BuildContext context) =>
      CupertinoColors.separator.resolveFrom(context);

  static Color accent(BuildContext context) => CupertinoColors.systemBlue.resolveFrom(context);

  static Color success(BuildContext context) => CupertinoColors.systemGreen.resolveFrom(context);

  static Color warning(BuildContext context) => CupertinoColors.systemOrange.resolveFrom(context);

  static Color danger(BuildContext context) => CupertinoColors.systemRed.resolveFrom(context);

  static bool isDark(BuildContext context) =>
      CupertinoTheme.brightnessOf(context) == Brightness.dark;

  /// The frosted nav-bar/card background every screen's
  /// `CupertinoSliverNavigationBar` sits on — previously computed inline,
  /// identically, in four separate screens.
  static Color navGlass(BuildContext context) {
    return isDark(context)
        ? const Color(0xFF0E1525).withValues(alpha: 0.72)
        : const Color(0xFFF2F6FC).withValues(alpha: 0.72);
  }
}
