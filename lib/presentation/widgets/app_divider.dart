import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_colors.dart';

/// A thin divider — horizontal by default, or [AppDivider.vertical] for a
/// short rule between side-by-side stats.
class AppDivider extends StatelessWidget {
  const AppDivider({super.key}) : height = null;

  const AppDivider.vertical({super.key, double this.height = 44});

  final double? height;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.separator(context);
    if (height == null) return Container(height: 1, color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Container(width: 1, height: height, color: color),
    );
  }
}
