import 'package:cupertino_ui/cupertino_ui.dart';

import 'app_text.dart';

/// A small-caps section label above a group of `GlassSurface` rows.
class GlassSectionHeader extends StatelessWidget {
  const GlassSectionHeader({super.key, required this.title, this.color});

  final String title;

  /// Overrides the default (secondary-label) color.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: AppText(title, role: AppTextRole.sectionHeader, color: color),
    );
  }
}
