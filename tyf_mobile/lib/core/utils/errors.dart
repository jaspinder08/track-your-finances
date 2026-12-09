import 'dart:async';
import 'dart:io';

/// A short, user-facing sentence for [error]. Messages we wrote ourselves
/// (StateError/FormatException) are shown as they are; network failures get
/// a plain hint; anything else gets a generic line, never a stack trace.
String friendlyError(Object error) {
  if (error is SocketException || error is TimeoutException) {
    return 'Check your internet connection and try again.';
  }
  if (error is StateError) return error.message;
  if (error is FormatException) return error.message;
  if (error is ArgumentError && error.message is String) {
    return error.message as String;
  }
  return 'Something went wrong. Please try again.';
}
