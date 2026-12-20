import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_colors.dart';
import 'app_card.dart';
import 'app_text.dart';

/// One option in a picker, or a standalone on/off chip. Selected options are
/// filled with the text color, which keeps yellow free for the main action.
class AppSegment extends StatelessWidget {
  const AppSegment({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.height = 38,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ink = selected ? AppColors.background(context) : AppColors.label(context);

    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          constraints: BoxConstraints(minHeight: height, minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.label(context) : const Color(0x00000000),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 17, color: ink),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: AppText(
                  label,
                  role: AppTextRole.pill,
                  color: ink,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A pick-one control built from [AppSegment]s.
class AppSegmentedControl<T> extends StatelessWidget {
  const AppSegmentedControl({
    super.key,
    required this.semanticsLabel,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelect,
    this.iconOf,
    this.expand = false,
    this.height = 38,
  });

  final String semanticsLabel;
  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onSelect;
  final IconData Function(T)? iconOf;

  /// Fill the available width with equal segments.
  final bool expand;
  final double height;

  @override
  Widget build(BuildContext context) {
    Widget segment(T value) {
      final child = AppSegment(
        label: labelOf(value),
        icon: iconOf?.call(value),
        selected: value == selected,
        height: height,
        onTap: () {
          if (value != selected) onSelect(value);
        },
      );
      return expand ? Expanded(child: child) : child;
    }

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '$semanticsLabel, currently ${labelOf(selected)}',
      child: AppCard(
        borderRadius: 6,
        padding: const EdgeInsets.all(3),
        color: AppColors.surfaceRaised(context),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [for (final value in values) segment(value)],
        ),
      ),
    );
  }
}
