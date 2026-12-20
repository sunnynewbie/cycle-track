import 'package:cupertino_ui/cupertino_ui.dart';

import 'app_text.dart';

/// A section label above a group of `AppCard` rows.
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({super.key, required this.title, this.color});

  final String title;

  /// Overrides the default (secondary-label) color.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: AppText(title, role: AppTextRole.sectionHeader, color: color),
    );
  }
}
