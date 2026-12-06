import 'package:cupertino_ui/cupertino_ui.dart';

import 'app_text.dart';
import 'glass_divider.dart';

/// A list row inside a `GlassSurface` card: an optional leading icon badge,
/// a title (with an optional subtitle under it), an optional trailing
/// widget (a value, a status pill, a switch, a chevron — the caller builds
/// it), and an optional bottom divider. Used everywhere a settings/detail
/// screen lists label-value pairs or tappable rows, instead of each screen
/// hand-rolling its own row widget.
class GlassListRow extends StatelessWidget {
  const GlassListRow({
    super.key,
    this.icon,
    this.iconColor,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.showDivider = false,
    this.semanticLabel,
    this.wrapSemantics = true,
  });

  final IconData? icon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showDivider;

  /// Overrides the default semantics label (`title`, or `'title, subtitle'`
  /// when there's a subtitle) — needed when `trailing` carries information
  /// (a status, a value) that belongs in the spoken label too.
  final String? semanticLabel;

  /// Set false when `trailing` already manages its own semantics (e.g. a
  /// [CupertinoSwitch]) — wrapping it in this row's `excludeSemantics: true`
  /// Semantics would otherwise hide its toggle semantics from TalkBack.
  final bool wrapSemantics;

  @override
  Widget build(BuildContext context) {
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final hasIcon = icon != null;

    final titleWidget = subtitle == null
        ? AppText(title, role: hasIcon ? AppTextRole.rowTitleEmphasis : AppTextRole.rowTitle)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText(title, role: AppTextRole.rowTitleEmphasis),
              const SizedBox(height: 2),
              AppText(subtitle!, role: AppTextRole.rowSubtitle),
            ],
          );

    final row = Row(
      children: [
        if (hasIcon) ...[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: (iconColor ?? labelColor).withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 17, color: iconColor ?? labelColor),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(child: titleWidget),
        if (trailing != null) Flexible(child: trailing!),
      ],
    );

    Widget content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: row,
    );

    if (onTap != null) {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: content,
      );
    }

    if (wrapSemantics) {
      content = Semantics(
        button: onTap != null,
        label: semanticLabel ?? (subtitle != null ? '$title, $subtitle' : title),
        excludeSemantics: true,
        child: content,
      );
    }

    return Column(
      children: [
        content,
        if (showDivider) const GlassDivider(),
      ],
    );
  }
}
