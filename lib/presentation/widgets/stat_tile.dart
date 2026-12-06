import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_colors.dart';
import 'app_text.dart';
import 'glass_surface.dart';

/// A label + big value stat display, used for every "here's one number"
/// spot in the app (live-ride metric tiles, history week/month totals,
/// share-card stats) instead of each screen reimplementing its own.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    this.icon,
    this.iconColor,
    required this.label,
    required this.value,
    this.unit = '',
    this.secondaryLine,
    this.card = true,
    this.valueFirst = false,
  });

  final IconData? icon;
  final Color? iconColor;
  final String label;
  final String value;
  final String unit;
  final String? secondaryLine;

  /// Wraps the tile in its own [GlassSurface] card (the live-ride metric
  /// tile's look) instead of being laid out bare inside the caller's own
  /// card (the history stats row's look).
  final bool card;

  /// Puts the value above the label instead of below it (the share card's
  /// look) instead of label-then-value (every other usage).
  final bool valueFirst;

  @override
  Widget build(BuildContext context) {
    final secondaryColor = AppColors.secondaryLabel(context);

    final labelLine = icon != null
        ? Row(
            children: [
              Icon(icon, size: 17, color: iconColor ?? secondaryColor),
              const SizedBox(width: 6),
              Flexible(
                child: AppText(
                  label,
                  role: AppTextRole.statLabelWithIcon,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          )
        : AppText(label, role: AppTextRole.statLabel);

    final valueLine = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          AppText(value, role: card ? AppTextRole.statValue : AppTextRole.statValueCompact),
          if (unit.isNotEmpty) ...[
            const SizedBox(width: 4),
            AppText(unit, role: AppTextRole.statUnit),
          ],
        ],
      ),
    );

    final secondaryText = secondaryLine == null
        ? null
        : Text(
            secondaryLine!,
            style: TextStyle(
              fontSize: 12,
              fontWeight: card ? FontWeight.w500 : FontWeight.w400,
              color: secondaryColor,
            ),
          );

    final children = valueFirst
        ? [
            valueLine,
            const SizedBox(height: 4),
            labelLine,
            if (secondaryText != null) ...[const SizedBox(height: 2), secondaryText],
          ]
        : [
            labelLine,
            SizedBox(height: card ? 10 : 4),
            valueLine,
            if (secondaryText != null) ...[const SizedBox(height: 2), secondaryText],
          ];

    final column = Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);

    if (!card) return column;

    final spoken = unit.isEmpty ? '$label: $value' : '$label: $value $unit';
    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: GlassSurface(
        borderRadius: 22,
        padding: const EdgeInsets.all(16),
        child: column,
      ),
    );
  }
}
