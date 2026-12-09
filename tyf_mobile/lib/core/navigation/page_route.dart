import 'package:flutter/material.dart';

import '../design/app_background.dart';

/// Full-screen page route used across the app.
///
/// Uses the platform page transition from the theme (Android: predictive
/// Back, so the page follows the back gesture; iOS: the native slide).
///
/// Non-opaque on purpose: Riverpod pauses listeners on routes hidden
/// behind an opaque page and resuming them mid-build on close throws when
/// data changed meanwhile (e.g. a goal was edited). Pages using this route
/// paint the app background themselves, so it looks the same.
Route<T> appPageRoute<T>(Widget page) =>
    _AppPageRoute<T>(builder: (_) => AppBackground(child: page));

class _AppPageRoute<T> extends MaterialPageRoute<T> {
  _AppPageRoute({required super.builder});

  @override
  bool get opaque => false;
}
