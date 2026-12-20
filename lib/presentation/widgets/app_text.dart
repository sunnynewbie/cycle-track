import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Which named style (from [AppTextStyles]) an [AppText] renders as, and
/// implicitly, via [AppText._mutedRoles], whether it defaults to
/// [AppColors.label] or [AppColors.secondaryLabel].
enum AppTextRole {
  screenTitle,
  pushedScreenTitle,
  sectionHeader,
  rowTitle,
  rowTitleEmphasis,
  rowSubtitle,
  listTitle,
  caption,
  pill,
  emptyTitle,
  body,
  statValue,
  statValueCompact,
  statUnit,
  statLabel,
  detailValue,
  heroValue,
  weekValue,
  heroUnit,
  bigValue,
  stopValue,
  heading,
  tabLabel,
  tabLabelSelected,
}

/// The app's low-level reusable text widget: pick a semantic [role] instead
/// of hand-writing a `TextStyle`, so every place in the app that means "list
/// row title" or "stat value" looks identical and can be restyled in one
/// place ([AppTextStyles]).
///
/// Color defaults to [AppColors.label] for prominent roles and
/// [AppColors.secondaryLabel] for muted/supporting ones; pass [color] to
/// override (e.g. an error banner's red, a selected tab's accent).
class AppText extends StatelessWidget {
  const AppText(
    this.data, {
    super.key,
    this.role = AppTextRole.rowTitle,
    this.color,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String data;
  final AppTextRole role;
  final Color? color;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  static const _mutedRoles = {
    AppTextRole.sectionHeader,
    AppTextRole.rowSubtitle,
    AppTextRole.caption,
    AppTextRole.body,
    AppTextRole.statUnit,
    AppTextRole.statLabel,
    AppTextRole.heroUnit,
  };

  static TextStyle _styleFor(AppTextRole role) {
    switch (role) {
      case AppTextRole.screenTitle:
        return AppTextStyles.screenTitle;
      case AppTextRole.pushedScreenTitle:
        return AppTextStyles.pushedScreenTitle;
      case AppTextRole.sectionHeader:
        return AppTextStyles.sectionHeader;
      case AppTextRole.rowTitle:
        return AppTextStyles.rowTitle;
      case AppTextRole.rowTitleEmphasis:
        return AppTextStyles.rowTitleEmphasis;
      case AppTextRole.rowSubtitle:
        return AppTextStyles.rowSubtitle;
      case AppTextRole.listTitle:
        return AppTextStyles.listTitle;
      case AppTextRole.caption:
        return AppTextStyles.caption;
      case AppTextRole.pill:
        return AppTextStyles.pill;
      case AppTextRole.emptyTitle:
        return AppTextStyles.emptyTitle;
      case AppTextRole.body:
        return AppTextStyles.body;
      case AppTextRole.statValue:
        return AppTextStyles.statValue;
      case AppTextRole.statValueCompact:
        return AppTextStyles.statValueCompact;
      case AppTextRole.statUnit:
        return AppTextStyles.statUnit;
      case AppTextRole.statLabel:
        return AppTextStyles.statLabel;
      case AppTextRole.detailValue:
        return AppTextStyles.detailValue;
      case AppTextRole.heroValue:
        return AppTextStyles.heroValue;
      case AppTextRole.weekValue:
        return AppTextStyles.weekValue;
      case AppTextRole.heroUnit:
        return AppTextStyles.heroUnit;
      case AppTextRole.bigValue:
        return AppTextStyles.bigValue;
      case AppTextRole.stopValue:
        return AppTextStyles.stopValue;
      case AppTextRole.heading:
        return AppTextStyles.heading;
      case AppTextRole.tabLabel:
        return AppTextStyles.tabLabel;
      case AppTextRole.tabLabelSelected:
        return AppTextStyles.tabLabelSelected;
    }
  }

  @override
  Widget build(BuildContext context) {
    final resolvedColor =
        color ?? (_mutedRoles.contains(role) ? AppColors.secondaryLabel(context) : AppColors.label(context));
    return Text(
      data,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      style: _styleFor(role).copyWith(
        color: resolvedColor,
        fontFamily: 'Overpass',
      ),
    );
  }
}
