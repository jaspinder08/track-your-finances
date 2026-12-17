import 'package:flutter/material.dart';

import '../../app/shell/top_bar.dart';

/// The header for every pushed (inner) page, delegating to [TopBar.page]
/// so inner screens share the exact same bar layout and [RoundIconButton]
/// styling as the main navigation tabs.
class InnerAppBar extends StatelessWidget implements PreferredSizeWidget {
  const InnerAppBar({super.key, this.title, this.actions, this.leading});

  final Widget? title;
  final List<Widget>? actions;

  /// Replaces the back button (rarely needed).
  final Widget? leading;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) =>
      TopBar.page(title: title, actions: actions, leading: leading);
}
