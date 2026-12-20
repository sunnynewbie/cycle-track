import 'package:cupertino_ui/cupertino_ui.dart';

/// The app's named text-style scale, as plain (colorless) [TextStyle]s —
/// color is applied separately by [AppText] from [AppColors], since the same
/// size/weight role is reused with different colors (a status pill's accent,
/// an error banner's red, a selected tab's accent).
class AppTextStyles {
  const AppTextStyles._();

  /// A tab's own title in `ScreenHeader`.
  static const screenTitle = TextStyle(
    fontSize: 34,
    fontWeight: FontWeight.w900,
    letterSpacing: -0.5,
    height: 1.15,
  );

  /// A pushed screen's title, next to the back button.
  static const pushedScreenTitle = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
  );

  /// Label above a group of rows, e.g. `AppSectionHeader`.
  static const sectionHeader = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );

  /// A plain list-row title with no leading icon.
  static const rowTitle = TextStyle(fontSize: 16, fontWeight: FontWeight.w400);

  /// A list-row title next to a leading icon badge, or otherwise emphasized.
  static const rowTitleEmphasis = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);

  /// The small line under a two-line list-row title.
  static const rowSubtitle = TextStyle(fontSize: 13, fontWeight: FontWeight.w400);

  /// A bold list title, e.g. a History row's distance.
  static const listTitle = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w900,
    letterSpacing: -0.3,
    height: 1.15,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// Small secondary text next to a title, e.g. History row's stat line.
  static const caption = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);

  /// A rounded status/accuracy pill's label.
  static const pill = TextStyle(fontSize: 14, fontWeight: FontWeight.w700);

  /// An empty-state's short heading (e.g. "No Rides Yet").
  static const emptyTitle = TextStyle(fontSize: 18, fontWeight: FontWeight.w600);

  /// Generic small body copy (empty-state subtext, inline error text).
  static const body = TextStyle(fontSize: 14, fontWeight: FontWeight.w400);

  /// A stat tile's big number, e.g. [StatTile]'s card-style value.
  static const statValue = TextStyle(
    fontSize: 34,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.8,
    height: 1.1,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// A stat tile's big number in its more compact (non-card) layout.
  static const statValueCompact = TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    height: 1.1,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// The unit suffix next to a stat value (e.g. "km", "bpm").
  static const statUnit = TextStyle(fontSize: 14, fontWeight: FontWeight.w500);

  /// A stat tile's label.
  static const statLabel = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);

  /// A `AppListRow`'s trailing value, e.g. the ride-detail screen's
  /// label/value rows (distance, duration, average speed, ...).
  static const detailValue = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// The live-ride screen's hero speed number.
  static const heroValue = TextStyle(
    fontSize: 124,
    fontWeight: FontWeight.w900,
    letterSpacing: -5.0,
    height: 0.8,
    leadingDistribution: TextLeadingDistribution.even,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// This week's distance on the Ride tab before a ride starts.
  static const weekValue = TextStyle(
    fontSize: 68,
    fontWeight: FontWeight.w900,
    letterSpacing: -2.0,
    height: 1.1,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// The unit next to or under a hero number.
  static const heroUnit = TextStyle(fontSize: 20, fontWeight: FontWeight.w700);

  /// Distance and time while recording.
  static const bigValue = TextStyle(
    fontSize: 56,
    fontWeight: FontWeight.w900,
    letterSpacing: -1.0,
    height: 1.1,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// A day's distance beside its stop on the Ride tab's road.
  static const stopValue = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w900,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// A short heading over a large number, or the recording status.
  static const heading = TextStyle(fontSize: 18, fontWeight: FontWeight.w800);

  /// The tab bar's label.
  static const tabLabel = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);

  /// The tab bar's label when selected.
  static const tabLabelSelected = TextStyle(fontSize: 16, fontWeight: FontWeight.w900);
}
