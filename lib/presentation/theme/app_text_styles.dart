import 'package:cupertino_ui/cupertino_ui.dart';

/// The app's named text-style scale, as plain (colorless) [TextStyle]s —
/// color is applied separately by [AppText] from [AppColors], since the same
/// size/weight role is reused with different colors (a status pill's accent,
/// an error banner's red, a selected tab's accent).
///
/// Every value here was lifted verbatim from a size/weight pairing that
/// previously appeared, copy-pasted, at three or more call sites across the
/// glass widgets and screens.
class AppTextStyles {
  const AppTextStyles._();

  /// Small-caps label above a group of rows, e.g. `GlassSectionHeader`.
  static const sectionHeader = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.6,
  );

  /// A plain list-row title with no leading icon.
  static const rowTitle = TextStyle(fontSize: 16, fontWeight: FontWeight.w400);

  /// A list-row title next to a leading icon badge, or otherwise emphasized.
  static const rowTitleEmphasis = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);

  /// The small line under a two-line list-row title.
  static const rowSubtitle = TextStyle(fontSize: 12, fontWeight: FontWeight.w400);

  /// A bold list title, e.g. a History row's date line.
  static const listTitle = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);

  /// Small secondary text next to a title, e.g. History row's stat line.
  static const caption = TextStyle(fontSize: 13, fontWeight: FontWeight.w500);

  /// A rounded status/accuracy pill's label.
  static const pill = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);

  /// An empty-state's short heading (e.g. "No Rides Yet").
  static const emptyTitle = TextStyle(fontSize: 18, fontWeight: FontWeight.w600);

  /// Generic small body copy (empty-state subtext, inline error text).
  static const body = TextStyle(fontSize: 14, fontWeight: FontWeight.w400);

  /// A stat tile's big number, e.g. [StatTile]'s card-style value.
  static const statValue = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// A stat tile's big number in its more compact (non-card) layout.
  static const statValueCompact = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// The unit suffix next to a stat value (e.g. "km", "bpm").
  static const statUnit = TextStyle(fontSize: 14, fontWeight: FontWeight.w500);

  /// A stat tile's label with no leading icon.
  static const statLabel = TextStyle(fontSize: 12, fontWeight: FontWeight.w500);

  /// A stat tile's label next to a leading icon.
  static const statLabelWithIcon = TextStyle(fontSize: 13, fontWeight: FontWeight.w500);

  /// A `GlassListRow`'s trailing value, e.g. the ride-detail screen's
  /// label/value rows (distance, duration, average speed, ...).
  static const detailValue = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// The live-ride screen's hero speed number.
  static const heroValue = TextStyle(
    fontSize: 72,
    fontWeight: FontWeight.w700,
    letterSpacing: -2.0,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// The unit under the hero speed number.
  static const heroUnit = TextStyle(fontSize: 17, fontWeight: FontWeight.w600);

  /// The floating tab bar's label.
  static const tabLabel = TextStyle(fontSize: 14, fontWeight: FontWeight.w500);

  /// The floating tab bar's label when selected.
  static const tabLabelSelected = TextStyle(fontSize: 14, fontWeight: FontWeight.w700);
}
