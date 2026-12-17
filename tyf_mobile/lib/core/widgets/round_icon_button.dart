import 'package:flutter/material.dart';

import '../design/surface.dart';

/// Round container icon button used in the top bar: subtle surface fill,
/// hairline border, 42×42 touch target, and circular ripple.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.badge,
    this.showDot = false,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;
  final int? badge;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = scheme.isLight;
    Widget button = Material(
      color: light ? scheme.surface : scheme.cardFill(0.65),
      shape: CircleBorder(
        side: BorderSide(color: scheme.cardBorder, width: 0.75),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          child: Icon(icon, size: 20, color: scheme.onSurface),
        ),
      ),
    );
    if (tooltip != null) {
      button = Tooltip(message: tooltip!, child: button);
    }
    if (showDot) {
      return Badge(
        backgroundColor: Theme.of(context).colorScheme.error,
        smallSize: 8,
        child: button,
      );
    }
    if (badge == null || badge == 0) return button;
    return Badge.count(
      count: badge!,
      backgroundColor: scheme.primary,
      child: button,
    );
  }
}
