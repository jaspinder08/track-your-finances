import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

/// A short, user-facing sentence for [error]. Messages we wrote ourselves
/// (StateError/FormatException) are shown as they are; network failures get
/// a plain hint; anything else gets a generic line, never a stack trace.
String friendlyError(Object error) {
  if (error is SocketException || error is TimeoutException) {
    return 'Check your internet connection and try again.';
  }
  if (error is FirebaseException) return _firebase(error);
  if (error is DatabaseException) {
    debugPrint('Database error: $error');
    return 'TYF couldn’t write to its storage on this phone. Close and '
        'reopen TYF, then try again.';
  }
  if (error is StateError) return error.message;
  if (error is FormatException) return error.message;
  if (error is ArgumentError && error.message is String) {
    return error.message as String;
  }
  debugPrint('Unexpected error: $error');
  return 'Something went wrong. Please try again.';
}

/// Couple Mode errors from Firebase (sign-in and the shared space). Each
/// names the cause, with the code in brackets for troubleshooting.
String _firebase(FirebaseException e) {
  debugPrint('Firebase error [${e.plugin}/${e.code}]: ${e.message}');
  final why = switch (e.code) {
    'network-request-failed' ||
    'unavailable' ||
    'deadline-exceeded' => 'Check your internet connection and try again.',
    'permission-denied' =>
      'The cloud refused the request. Its sharing rules aren’t set up for '
          'this version of TYF yet.',
    'operation-not-allowed' =>
      'Google sign-in isn’t turned on for sharing in TYF’s cloud yet.',
    'not-found' ||
    'failed-precondition' => 'TYF’s cloud database isn’t set up yet.',
    'invalid-credential' ||
    'user-disabled' ||
    'user-token-expired' => 'Google sign-in didn’t work. Try signing in again.',
    _ => 'The cloud didn’t respond as expected. Try again.',
  };
  return '$why (${e.code})';
}
