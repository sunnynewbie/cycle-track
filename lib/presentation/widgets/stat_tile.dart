import 'package:cupertino_ui/cupertino_ui.dart';

import 'app_card.dart';
import 'app_text.dart';

/// A label above a big number: live metrics, ride totals, history summaries.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.unit = '',
    this.secondaryLine,
    this.card = true,
  });

  final String label;
  final String value;
  final String unit;
  final String? secondaryLine;

  /// Wraps the tile in its own card. False lays it out bare inside the
  /// caller's card, with a slightly smaller number.
  final bool card;

  @override
  Widget build(BuildContext context) {
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppText(
          label,
          role: AppTextRole.statLabel,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              AppText(
                value,
                role: card ? AppTextRole.statValue : AppTextRole.statValueCompact,
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                AppText(unit, role: AppTextRole.statUnit),
              ],
            ],
          ),
        ),
        if (secondaryLine != null) ...[
          const SizedBox(height: 2),
          AppText(
            secondaryLine!,
            role: AppTextRole.caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );

    if (!card) return column;

    return Semantics(
      label: [
        unit.isEmpty ? '$label: $value' : '$label: $value $unit',
        ?secondaryLine,
      ].join('. '),
      excludeSemantics: true,
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: SizedBox(width: double.infinity, child: column),
      ),
    );
  }
}
