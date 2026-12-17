import 'package:flutter/material.dart';
import '../../core/design/app_icons.dart';
import '../../core/design/surface.dart';
import '../../core/design/palette.dart';
import '../../core/design/tokens.dart';

/// One tab in the floating nav bar.
class NavItem {
  const NavItem(this.icon, this.selectedIcon, this.label);
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Pill-shaped bottom bar floating above content, with a large + button
/// in the middle. Two tabs sit on each side of the + button.
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    required this.onAdd,
  }) : assert(items.length == 4);

  final List<NavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget tab(int i) {
      final selected = i == currentIndex;
      final item = items[i];
      return Expanded(
        child: Semantics(
          container: true,
          button: true,
          selected: selected,
          label: item.label,
          excludeSemantics: true,
          onTap: () => onTap(i),
          child: Tooltip(
            message: item.label,
            child: InkResponse(
              onTap: () => onTap(i),
              radius: 32,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 48,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected
                      ? scheme.primary.withValues(alpha: 0.18)
                      : Colors.transparent,
                ),
                child: Icon(
                  selected ? item.selectedIcon : item.icon,
                  color: selected ? scheme.primary : scheme.onSurface,
                  semanticLabel: item.label,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final light = scheme.brightness == Brightness.light;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          // Flat surface with a hairline and a neutral lift: no accent
          // gradient or coloured glow.
          decoration: BoxDecoration(
            color: light ? Colors.white : scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: scheme.cardBorder),
            boxShadow: light
                ? const [
                    BoxShadow(
                      color: AppPalette.shadow,
                      blurRadius: 20,
                      offset: Offset(0, 6),
                      spreadRadius: -4,
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              tab(0),
              tab(1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: SizedBox.square(
                  dimension: 50,
                  child: FloatingActionButton(
                    heroTag: 'add',
                    onPressed: onAdd,
                    elevation: 0,
                    shape: const CircleBorder(),
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    tooltip: 'Add transaction',
                    child: const Icon(AppIcons.addRounded, size: 28),
                  ),
                ),
              ),
              tab(2),
              tab(3),
            ],
          ),
        ),
      ),
    );
  }
}
