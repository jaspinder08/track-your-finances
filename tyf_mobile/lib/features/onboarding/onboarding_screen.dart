import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/design/category_icons.dart';

/// First-run onboarding: three pages (calendar, SMS tracking, budgets),
/// each illustrated with a small piece of the real app rather than stock art.
///
/// Colours come from the app theme (one Blue accent, neutral surfaces), so
/// the same widget works in light and dark. Illustrations animate in when a
/// page becomes visible, and appear instantly when the system "Remove
/// animations" setting is on.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onGetStarted,
    required this.onSignIn,
  });

  /// Called by "Get started" and by "Skip".
  final VoidCallback onGetStarted;

  /// Called by "I already have an account".
  final VoidCallback onSignIn;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  static const _pages = <_PageData>[
    _PageData(
      title: 'Every rupee,\non a calendar',
      body:
          'Add an expense in seconds. Darker days are the days you spent '
          'more, and a tap shows exactly where it went.',
    ),
    _PageData(
      title: 'Your bank SMS,\nlogged for you',
      body:
          'TYF reads payment messages on your phone and turns them into '
          'entries. Nothing leaves your phone unless you back it up.',
    ),
    _PageData(
      title: 'Budgets that\nkeep pace with you',
      body:
          'Set a limit for each category and a goal to save for. TYF tells '
          'you how much you can spend each day to stay on track.',
    ),
  ];

  bool get _isLast => _page == _pages.length - 1;

  void _next() {
    HapticFeedback.selectionClick();
    final reduce = MediaQuery.of(context).disableAnimations;
    if (reduce) {
      _controller.jumpToPage(_page + 1);
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final c = _OnbColors.of(context);

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Brand + Skip
            SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '₹',
                        style: TextStyle(
                          color: scheme.onPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'TYF',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    const Spacer(),
                    if (!_isLast)
                      TextButton(
                        onPressed: widget.onGetStarted,
                        style: TextButton.styleFrom(
                          foregroundColor: c.sub,
                          minimumSize: const Size(48, 48),
                        ),
                        child: const Text(
                          'Skip',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (i) {
                  HapticFeedback.selectionClick();
                  setState(() => _page = i);
                },
                itemBuilder: (context, i) {
                  final art = switch (i) {
                    0 => _CalendarArt(active: _page == 0),
                    1 => _SmsArt(active: _page == 1),
                    _ => _BudgetArt(active: _page == 2),
                  };
                  return _OnbPage(data: _pages[i], art: art);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: _isLast
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Dots(count: _pages.length, index: _page),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: widget.onGetStarted,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text('Get started'),
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: widget.onSignIn,
                          style: TextButton.styleFrom(
                            foregroundColor: c.accentText,
                            minimumSize: const Size(48, 48),
                          ),
                          child: const Text(
                            'I already have an account',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        _Dots(count: _pages.length, index: _page),
                        const Spacer(),
                        FilledButton(
                          onPressed: _next,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(120, 54),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Next'),
                              SizedBox(width: 6),
                              Icon(Icons.chevron_right_rounded, size: 22),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PageData {
  const _PageData({required this.title, required this.body});
  final String title;
  final String body;
}

class _OnbPage extends StatelessWidget {
  const _OnbPage({required this.data, required this.art});
  final _PageData data;
  final Widget art;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = _OnbColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Center(child: art)),
          Semantics(
            header: true,
            child: Text(
              data.title,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 30,
                height: 1.12,
                letterSpacing: -0.8,
                color: c.text,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            data.body,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: c.sub,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});
  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = _OnbColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final reduce = MediaQuery.of(context).disableAnimations;
    return Semantics(
      label: 'Page ${index + 1} of $count',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              margin: const EdgeInsets.only(right: 6),
              width: i == index ? 22 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i == index ? scheme.primary : c.faint,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Illustrations
// ---------------------------------------------------------------------------

/// Plays a 0→1 progress once each time [active] becomes true. Instant when
/// the system asks for reduced motion.
mixin _PlayOnActive<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  late final AnimationController anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  bool get isActive;

  // Runs after the current frame so the animation never starts mid-build.
  void play() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        anim.value = 1;
      } else {
        anim.forward(from: 0);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (isActive && anim.value == 0) play();
  }

  @override
  void didUpdateWidget(covariant T oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (isActive && !_wasActive(oldWidget)) play();
  }

  bool _wasActive(T oldWidget);

  @override
  void dispose() {
    anim.dispose();
    super.dispose();
  }

  /// Progress of an item that starts at [start] (0..1) of the timeline.
  double stagger(double start, [double length = 0.35]) {
    final t = ((anim.value - start) / length).clamp(0.0, 1.0);
    return Curves.easeOutCubic.transform(t);
  }
}

/// Fades and lifts [child] by progress [t].
Widget _rise(double t, Widget child) => Opacity(
  opacity: t,
  child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: child),
);

class _CalendarArt extends StatefulWidget {
  const _CalendarArt({required this.active});
  final bool active;
  @override
  State<_CalendarArt> createState() => _CalendarArtState();
}

class _CalendarArtState extends State<_CalendarArt>
    with SingleTickerProviderStateMixin, _PlayOnActive {
  @override
  bool get isActive => widget.active;
  @override
  bool _wasActive(_CalendarArt old) => old.active;

  // Two weeks of sample spending (8–21 Nov); 0 means nothing spent.
  static const _spend = <int, int>{
    8: 1580, 9: 220, 10: 760, 11: 0, 12: 1340, 13: 450, 14: 850,
    15: 4200, 16: 310, 17: 690, 18: 0, 19: 1120, 20: 530, 21: 2380,
  };
  static const _selected = 15;

  @override
  Widget build(BuildContext context) {
    final c = _OnbColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final maxSpend = _spend.values.reduce(math.max);

    String short(int v) => v >= 1000
        ? '${(v / 1000).toStringAsFixed(1).replaceAll('.0', '')}k'
        : '$v';

    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: anim,
        builder: (context, _) {
          final days = _spend.keys.toList();
          return SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _rise(
                  stagger(0),
                  _Card(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
                          child: Row(
                            children: [
                              Text('November', style: _num(14, c.text)),
                              const Spacer(),
                              Text('₹24,589', style: _num(14, c.sub)),
                            ],
                          ),
                        ),
                        Row(
                          children: [
                            for (final d in 'SMTWTFS'.split(''))
                              Expanded(
                                child: Center(
                                  child: Text(
                                    d,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: c.sub,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        for (var row = 0; row < 2; row++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Row(
                              children: [
                                for (var col = 0; col < 7; col++)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 2.5,
                                      ),
                                      child: Builder(
                                        builder: (context) {
                                          final i = row * 7 + col;
                                          final day = days[i];
                                          final s = _spend[day]!;
                                          // Days fill in one after another.
                                          final t = stagger(0.1 + i * 0.035, 0.25);
                                          final sel = day == _selected && t > 0.99;
                                          final heat = s == 0
                                              ? 0.0
                                              : (c.dark ? 0.10 : 0.08) +
                                                    (c.dark ? 0.55 : 0.42) *
                                                        (s / maxSpend);
                                          return Container(
                                            height: 38,
                                            decoration: BoxDecoration(
                                              color: sel
                                                  ? scheme.primary
                                                  : scheme.primary.withValues(
                                                      alpha: heat * t,
                                                    ),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Text(
                                                  '$day',
                                                  style: _num(
                                                    13,
                                                    sel
                                                        ? scheme.onPrimary
                                                        : c.text,
                                                  ),
                                                ),
                                                if (s > 0)
                                                  Text(
                                                    short(s),
                                                    style: TextStyle(
                                                      fontSize: 8.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: (sel
                                                              ? scheme.onPrimary
                                                              : c.text)
                                                          .withValues(
                                                            alpha: 0.8,
                                                          ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _rise(
                  stagger(0.65),
                  SizedBox(
                    width: 286,
                    child: _Card(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: _EntryRow(
                        cat: _Cat.shopping,
                        title: 'Diwali shopping',
                        meta: 'Sun, 15 Nov · Card',
                        amount: '−₹3,150',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SmsArt extends StatefulWidget {
  const _SmsArt({required this.active});
  final bool active;
  @override
  State<_SmsArt> createState() => _SmsArtState();
}

class _SmsArtState extends State<_SmsArt>
    with SingleTickerProviderStateMixin, _PlayOnActive {
  @override
  bool get isActive => widget.active;
  @override
  bool _wasActive(_SmsArt old) => old.active;

  @override
  Widget build(BuildContext context) {
    final c = _OnbColors.of(context);
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: anim,
        builder: (context, _) => SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _rise(
                stagger(0),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 272,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    decoration: BoxDecoration(
                      color: c.raised,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(18),
                        topRight: Radius.circular(18),
                        bottomRight: Radius.circular(18),
                        bottomLeft: Radius.circular(6),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'HDFCBK · 1:16 PM',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: c.sub,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Rs.460.00 debited from a/c **4821 to SARAVANA '
                          'BHAVAN via UPI. Ref 6123...',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: c.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Opacity(
                opacity: stagger(0.35, 0.2),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: c.accentText,
                    size: 26,
                  ),
                ),
              ),
              _rise(
                stagger(0.5),
                Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: 300,
                    child: _Card(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _EntryRow(
                            cat: _Cat.food,
                            title: 'Saravana Bhavan',
                            meta: 'Food · UPI · 1:15 PM',
                            amount: '−₹460',
                          ),
                          const SizedBox(height: 10),
                          Opacity(
                            opacity: stagger(0.8, 0.2),
                            child: Row(
                              children: [
                                _Tag(
                                  'Found in SMS',
                                  bg: Theme.of(context).colorScheme.primary
                                      .withValues(alpha: c.dark ? 0.2 : 0.12),
                                  fg: c.accentText,
                                ),
                                const SizedBox(width: 8),
                                _Tag('Tap to edit', bg: c.raised, fg: c.sub),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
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

class _BudgetArt extends StatefulWidget {
  const _BudgetArt({required this.active});
  final bool active;
  @override
  State<_BudgetArt> createState() => _BudgetArtState();
}

class _BudgetArtState extends State<_BudgetArt>
    with SingleTickerProviderStateMixin, _PlayOnActive {
  @override
  bool get isActive => widget.active;
  @override
  bool _wasActive(_BudgetArt old) => old.active;

  @override
  Widget build(BuildContext context) {
    final c = _OnbColors.of(context);
    final scheme = Theme.of(context).colorScheme;

    Widget budget(
      _Cat cat,
      int spent,
      int limit,
      String note,
      double start, {
      bool over = false,
    }) {
      final fill = (spent / limit).clamp(0.0, 1.0) * stagger(start + 0.1, 0.5);
      return _rise(
        stagger(start),
        _Card(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _CatIcon(cat, size: 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      cat.label,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: c.text,
                      ),
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: _inr(spent), style: _num(14, c.text)),
                        TextSpan(
                          text: ' / ${_inr(limit)}',
                          style: TextStyle(fontSize: 12, color: c.sub),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: SizedBox(
                  height: 8,
                  child: Stack(
                    children: [
                      Positioned.fill(child: ColoredBox(color: c.raised)),
                      FractionallySizedBox(
                        widthFactor: fill,
                        child: ColoredBox(color: cat.color),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                note,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: over ? c.expense : c.sub,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: anim,
        builder: (context, _) => SizedBox(
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              budget(_Cat.food, 6240, 8000, '₹290 a day left until 30 Nov', 0),
              const SizedBox(height: 12),
              budget(_Cat.fun, 2900, 2500, '₹400 over budget', 0.15, over: true),
              const SizedBox(height: 12),
              _rise(
                stagger(0.3),
                _Card(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 54,
                        height: 54,
                        child: CustomPaint(
                          painter: _RingPainter(
                            progress: 0.6 * stagger(0.4, 0.55),
                            track: c.raised,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Goa trip in March',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: c.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '₹18,000 of ₹30,000 saved',
                            style: TextStyle(fontSize: 12.5, color: c.sub),
                          ),
                        ],
                      ),
                    ],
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

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.track,
    required this.color,
  });
  final double progress;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 6.0;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(r, 0, math.pi * 2, false, base);
    if (progress <= 0) return;
    final fg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * progress, false, fg);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}

// ---------------------------------------------------------------------------
// Small building blocks
// ---------------------------------------------------------------------------

class _Card extends StatelessWidget {
  const _Card({required this.child, required this.padding});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = _OnbColors.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
        border: c.dark ? Border.all(color: c.line) : null,
        boxShadow: c.dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0D14161E),
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
                BoxShadow(
                  color: Color(0x0D14161E),
                  blurRadius: 14,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: child,
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.cat,
    required this.title,
    required this.meta,
    required this.amount,
  });
  final _Cat cat;
  final String title;
  final String meta;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final c = _OnbColors.of(context);
    return Row(
      children: [
        _CatIcon(cat, size: 38),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(meta, style: TextStyle(fontSize: 12.5, color: c.sub)),
            ],
          ),
        ),
        Text(amount, style: _num(14, c.text)),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {required this.bg, required this.fg});
  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
    ),
  );
}

/// Category marker: solid colour with a white icon in light mode, a faint
/// tint with a coloured icon in dark mode.
class _CatIcon extends StatelessWidget {
  const _CatIcon(this.cat, {required this.size});
  final _Cat cat;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: dark ? cat.color.withValues(alpha: 0.16) : cat.color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        cat.icon,
        size: size * 0.5,
        color: dark ? cat.color : Colors.white,
      ),
    );
  }
}

enum _Cat {
  food('Food', Color(0xFFF2762E), 'forkKnife'),
  shopping('Shopping', Color(0xFFE0457B), 'shoppingBag'),
  fun('Fun', Color(0xFF8E6BE8), 'filmSlate');

  const _Cat(this.label, this.color, this.iconKey);
  final String label;
  final Color color;
  final String iconKey;
  IconData get icon => CategoryIcons.all[iconKey]!;
}

/// Neutral colours for these screens, matching the single-accent theme.
class _OnbColors {
  const _OnbColors._({
    required this.dark,
    required this.bg,
    required this.card,
    required this.raised,
    required this.text,
    required this.sub,
    required this.faint,
    required this.line,
    required this.accentText,
    required this.expense,
  });

  final bool dark;
  final Color bg, card, raised, text, sub, faint, line, accentText, expense;

  static _OnbColors of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark
        ? const _OnbColors._(
            dark: true,
            bg: Color(0xFF0E0E12),
            card: Color(0xFF18181D),
            raised: Color(0xFF22222A),
            text: Color(0xFFF3F3F6),
            sub: Color(0xFF9A9AA6),
            faint: Color(0xFF5D5D68),
            line: Color(0xFF26262E),
            accentText: Color(0xFF7FA6FF),
            expense: Color(0xFFFF6B6B),
          )
        : const _OnbColors._(
            dark: false,
            bg: Color(0xFFF4F5F7),
            card: Color(0xFFFFFFFF),
            raised: Color(0xFFECEDF1),
            text: Color(0xFF15161C),
            sub: Color(0xFF6B6E78),
            faint: Color(0xFFA9ACB5),
            line: Color(0xFFE7E8EC),
            accentText: Color(0xFF2A5FD0),
            expense: Color(0xFFC42F35),
          );
  }
}

TextStyle _num(double size, Color color) => TextStyle(
  fontFamily: 'Manrope',
  fontSize: size,
  fontWeight: FontWeight.w700,
  color: color,
  fontFeatures: const [FontFeature.tabularFigures()],
);

String _inr(int v) {
  final s = v.toString();
  if (s.length <= 3) return '₹$s';
  final last3 = s.substring(s.length - 3);
  var rest = s.substring(0, s.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '₹${parts.join(',')},$last3';
}
