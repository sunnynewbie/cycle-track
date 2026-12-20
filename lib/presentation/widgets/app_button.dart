import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_colors.dart';

enum AppButtonKind { primary, neutral, danger }

/// The app's large solid action button. Always opaque, so it never looks
/// washed out; disabled buttons turn grey rather than translucent.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = AppButtonKind.primary,
    this.icon,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonKind kind;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final (fill, enabledInk) = switch (kind) {
      AppButtonKind.primary => (AppColors.accent(context), AppColors.onAccent),
      AppButtonKind.neutral => (
          AppColors.surfaceRaised(context),
          AppColors.label(context),
        ),
      AppButtonKind.danger => (
          AppColors.danger(context),
          AppColors.onDanger(context),
        ),
    };
    final ink = onPressed == null ? AppColors.secondaryLabel(context) : enabledInk;

    return SizedBox(
      width: double.infinity,
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        minimumSize: const Size(60, 60),
        borderRadius: BorderRadius.circular(18),
        color: fill,
        disabledColor: AppColors.surfaceRaised(context),
        onPressed: onPressed,
        child: busy
            ? CupertinoActivityIndicator(color: ink)
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 20, color: ink),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        color: ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// A 48px icon button for screen headers.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.color,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      button: true,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size(48, 48),
        borderRadius: BorderRadius.circular(14),
        color: AppColors.surfaceRaised(context),
        disabledColor: AppColors.surfaceRaised(context),
        onPressed: onPressed,
        child: Icon(
          icon,
          size: 21,
          color: onPressed == null
              ? AppColors.secondaryLabel(context)
              : color ?? AppColors.label(context),
        ),
      ),
    );
  }
}
