import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_colors.dart';
import 'app_text.dart';

/// One figure on a ruled line: its name on the left, the number on the right.
class StatRow extends StatelessWidget {
  const StatRow({super.key, required this.label, required this.value, this.unit = ''});

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: unit.isEmpty ? '$label: $value' : '$label: $value $unit',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.separator(context))),
        ),
        child: Row(
          children: [
            Expanded(
              child: AppText(
                label,
                role: AppTextRole.rowTitleEmphasis,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                AppText(value, role: AppTextRole.listTitle),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  AppText(unit, role: AppTextRole.statUnit),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
