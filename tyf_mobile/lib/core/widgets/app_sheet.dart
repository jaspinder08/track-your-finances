import 'package:flutter/material.dart';

/// Opens a modal bottom sheet with TYF's unified drag handle, safe area,
/// scroll-control, and theme shape.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool showDragHandle = true,
  bool useSafeArea = true,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: isScrollControlled,
  showDragHandle: showDragHandle,
  useSafeArea: useSafeArea,
  builder: builder,
);
