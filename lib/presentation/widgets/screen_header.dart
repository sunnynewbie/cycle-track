import 'package:cupertino_ui/cupertino_ui.dart';

import 'app_button.dart';
import 'app_text.dart';

/// The one header used by every screen: a bold left-aligned title, with an
/// optional back button, a line of supporting status, and actions.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.showBack = false,
    this.actions = const [],
  });

  final String title;
  final Widget? subtitle;
  final bool showBack;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              if (showBack) ...[
                AppIconButton(
                  icon: CupertinoIcons.chevron_back,
                  semanticLabel: 'Back',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      header: true,
                      child: AppText(
                        title,
                        role: showBack
                            ? AppTextRole.pushedScreenTitle
                            : AppTextRole.screenTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ?subtitle,
                  ],
                ),
              ),
              for (final action in actions) ...[const SizedBox(width: 8), action],
            ],
          ),
        ),
      ),
    );
  }
}
