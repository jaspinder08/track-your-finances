import 'package:flutter/material.dart';
import '../../core/design/tokens.dart';

/// First-launch splash: the TYF icon springs in, the name and tagline
/// rise after it, then [onDone]. With "Remove animations" on, everything
/// shows at once.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  // Icon: fade in fast, scale 0.72 → 1 with a slight overshoot.
  late final _iconFade = CurvedAnimation(
    parent: _c,
    curve: const Interval(0, 0.35, curve: Curves.easeOut),
  );
  late final _iconScale = Tween(begin: 0.72, end: 1.0).animate(
    CurvedAnimation(
      parent: _c,
      curve: const Interval(0, 0.6, curve: Curves.easeOutBack),
    ),
  );

  // Name, then tagline: fade and rise 12px.
  late final _name = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.35, 0.75, curve: Curves.easeOutCubic),
  );
  late final _tagline = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.5, 0.9, curve: Curves.easeOutCubic),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reduce = MediaQuery.of(context).disableAnimations;
    if (reduce) {
      _c.value = 1;
      _finishAfter(const Duration(milliseconds: 900));
    } else {
      _c.forward().then(
        (_) => _finishAfter(const Duration(milliseconds: 450)),
      );
    }
  }

  void _finishAfter(Duration d) => Future.delayed(d, () {
    if (mounted) widget.onDone();
  });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _rise(Animation<double> a, Widget child) => AnimatedBuilder(
    animation: a,
    child: child,
    builder: (_, child) => Opacity(
      opacity: a.value,
      child: Transform.translate(
        offset: Offset(0, 12 * (1 - a.value)),
        child: child,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: Center(
        child: Semantics(
          label: 'TYF, Track Your Finances',
          excludeSemantics: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FadeTransition(
                opacity: _iconFade,
                child: ScaleTransition(
                  scale: _iconScale,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.listCard),
                    child: Image.asset(
                      'assets/icon/tyf-brand-192.png',
                      width: 88,
                      height: 88,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              _rise(
                _name,
                Text(
                  'TYF',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontWeight: FontWeight.w800,
                    fontSize: 30,
                    letterSpacing: -0.5,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              _rise(
                _tagline,
                Text(
                  'Track Your Finances',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
