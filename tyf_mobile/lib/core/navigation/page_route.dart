import 'package:flutter/material.dart';

import '../design/app_background.dart';

/// Full-screen page route used across the app.
///
/// Uses the platform page transition from the theme (Android: predictive
/// Back, so the page follows the back gesture; iOS: the native slide).
Route<T> appPageRoute<T>(Widget page) =>
    MaterialPageRoute<T>(builder: (_) => AppBackground(child: page));
