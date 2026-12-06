import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_colors.dart';

/// A hairline divider matching the app's separator styling — horizontal by
/// default, or [GlassDivider.vertical] for a short rule between side-by-side
/// stat columns. Used in place of a screen's own private divider widget, so
/// every list/row divider in the app looks identical.
class GlassDivider extends StatelessWidget {
  const GlassDivider({super.key})
      : _isVertical = false,
        height = 44,
        color = null;

  const GlassDivider.vertical({super.key, this.height = 44, this.color})
      : _isVertical = true;

  final bool _isVertical;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (_isVertical) {
      final resolved = color ?? AppColors.secondaryLabel(context);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Container(width: 0.5, height: height, color: resolved.withValues(alpha: 0.25)),
      );
    }
    final resolved = AppColors.separator(context);
    return Container(height: 0.5, color: resolved.withValues(alpha: 0.35));
  }
}
