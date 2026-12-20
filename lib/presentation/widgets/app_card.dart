import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_colors.dart';

/// The app's solid card surface. Gains a visible outline when the system's
/// high-contrast setting is on.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.borderRadius = 20,
    this.padding,
    this.color,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;

  /// Defaults to [AppColors.surface].
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? AppColors.surface(context),
        borderRadius: BorderRadius.circular(borderRadius),
        border: MediaQuery.highContrastOf(context)
            ? Border.all(color: AppColors.secondaryLabel(context), width: 1.5)
            : null,
      ),
      child: child,
    );
  }
}
