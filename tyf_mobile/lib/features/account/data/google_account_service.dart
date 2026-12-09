import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../app/theme/theme_controller.dart';
import '../../../firebase_options.dart';

const driveAppDataScope = 'https://www.googleapis.com/auth/drive.appdata';

const kConnectedGoogleEmail = 'connected_google_email';
const kConnectedGoogleName = 'connected_google_name';
const kConnectedGooglePhoto = 'connected_google_photo';
const kDriveAuthorized = 'google_drive_authorized';

@immutable
class GoogleAccountState {
  const GoogleAccountState({
    this.email,
    this.displayName,
    this.photoUrl,
    this.driveAuthorized = false,
    this.firebaseUid,
    this.busy = false,
    this.error,
  });

  final String? email;
  final String? displayName;
  final String? photoUrl;
  final bool driveAuthorized;
  final String? firebaseUid;
  final bool busy;
  final String? error;

  bool get isConnected => email != null && email!.isNotEmpty;
  bool get isFirebaseConnected => firebaseUid != null && firebaseUid!.isNotEmpty;

  GoogleAccountState copyWith({
    String? email,
    String? displayName,
    String? photoUrl,
    bool? driveAuthorized,
    String? firebaseUid,
    bool? busy,
    String? error,
    bool clearAccount = false,
    bool clearError = false,
  }) => GoogleAccountState(
    email: clearAccount ? null : (email ?? this.email),
    displayName: clearAccount ? null : (displayName ?? this.displayName),
    photoUrl: clearAccount ? null : (photoUrl ?? this.photoUrl),
    driveAuthorized: clearAccount
        ? false
        : (driveAuthorized ?? this.driveAuthorized),
    firebaseUid: clearAccount ? null : (firebaseUid ?? this.firebaseUid),
    busy: busy ?? this.busy,
    error: clearError ? null : (error ?? this.error),
  );
}

/// Abstracts platform Google Sign-In & Firebase Auth so unit/widget tests can
/// substitute a deterministic fake without native OAuth dialogs.
abstract class GoogleAuthClient {
  Future<({String email, String? displayName, String? photoUrl, String? idToken})?>
  signIn();
  Future<String?> authorizeDriveAccessToken({bool promptIfNeeded = true});
  Future<String?> signInFirebaseWithGoogle({String? idToken});
  Future<void> signOut();
}

class LiveGoogleAuthClient implements GoogleAuthClient {
  bool _initialized = false;
  GoogleSignInAccount? _account;

  Future<void> _ensureInit() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize();
    _initialized = true;
  }

  Future<void> _ensureFirebase() async {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  }

  @override
  Future<
    ({String email, String? displayName, String? photoUrl, String? idToken})?
  >
  signIn() async {
    await _ensureInit();
    try {
      _account = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
    final acc = _account!;
    return (
      email: acc.email,
      displayName: acc.displayName,
      photoUrl: acc.photoUrl,
      idToken: acc.authentication.idToken,
    );
  }

  @override
  Future<String?> authorizeDriveAccessToken({bool promptIfNeeded = true}) async {
    await _ensureInit();
    final acc = _account ?? await GoogleSignIn.instance.attemptLightweightAuthentication();
    if (acc == null) return null;
    _account = acc;
    final existing = await acc.authorizationClient.authorizationForScopes([
      driveAppDataScope,
    ]);
    if (existing != null) return existing.accessToken;
    if (!promptIfNeeded) return null;
    final granted = await acc.authorizationClient.authorizeScopes([
      driveAppDataScope,
    ]);
    return granted.accessToken;
  }

  @override
  Future<String?> signInFirebaseWithGoogle({String? idToken}) async {
    await _ensureFirebase();
    final current = FirebaseAuth.instance.currentUser;
    if (current != null && !current.isAnonymous) return current.uid;

    final acc = _account ?? await GoogleSignIn.instance.attemptLightweightAuthentication();
    final token = idToken ?? acc?.authentication.idToken;
    if (token == null) return null;
    final cred = await FirebaseAuth.instance.signInWithCredential(
      GoogleAuthProvider.credential(idToken: token),
    );
    return cred.user?.uid;
  }

  @override
  Future<void> signOut() async {
    _account = null;
    try {
      await _ensureInit();
      await GoogleSignIn.instance.disconnect();
    } catch (_) {}
    try {
      if (Firebase.apps.isNotEmpty) {
        await FirebaseAuth.instance.signOut();
      }
    } catch (_) {}
  }
}

final googleAuthClientProvider = Provider<GoogleAuthClient>(
  (ref) => LiveGoogleAuthClient(),
);

final googleAccountProvider =
    NotifierProvider<GoogleAccountNotifier, GoogleAccountState>(
      GoogleAccountNotifier.new,
    );

class GoogleAccountNotifier extends Notifier<GoogleAccountState> {
  @override
  GoogleAccountState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return GoogleAccountState(
      email: prefs?.getString(kConnectedGoogleEmail),
      displayName: prefs?.getString(kConnectedGoogleName),
      photoUrl: prefs?.getString(kConnectedGooglePhoto),
      driveAuthorized: prefs?.getBool(kDriveAuthorized) == true,
    );
  }

  Future<bool> connect() async {
    if (state.busy) return false;
    state = state.copyWith(busy: true, clearError: true);
    try {
      final client = ref.read(googleAuthClientProvider);
      final account = await client.signIn();
      if (account == null) {
        state = state.copyWith(busy: false);
        return false;
      }
      final prefs = ref.read(sharedPreferencesProvider);
      await prefs?.setString(kConnectedGoogleEmail, account.email);
      if (account.displayName != null) {
        await prefs?.setString(kConnectedGoogleName, account.displayName!);
      }
      if (account.photoUrl != null) {
        await prefs?.setString(kConnectedGooglePhoto, account.photoUrl!);
      }
      state = state.copyWith(
        email: account.email,
        displayName: account.displayName,
        photoUrl: account.photoUrl,
        driveAuthorized: false,
        busy: false,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        busy: false,
        error: 'Could not connect Google account.',
      );
      return false;
    }
  }

  Future<String?> authorizeDrive({bool promptIfNeeded = true}) async {
    if (!state.isConnected) return null;
    try {
      final token = await ref
          .read(googleAuthClientProvider)
          .authorizeDriveAccessToken(promptIfNeeded: promptIfNeeded);
      final ok = token != null && token.isNotEmpty;
      await ref.read(sharedPreferencesProvider)?.setBool(kDriveAuthorized, ok);
      state = state.copyWith(driveAuthorized: ok, clearError: true);
      return token;
    } catch (_) {
      await ref.read(sharedPreferencesProvider)?.setBool(kDriveAuthorized, false);
      state = state.copyWith(
        driveAuthorized: false,
        error: 'Google Drive authorization is required.',
      );
      return null;
    }
  }

  Future<String?> ensureFirebaseUid() async {
    if (!state.isConnected) return null;
    try {
      final uid = await ref
          .read(googleAuthClientProvider)
          .signInFirebaseWithGoogle();
      if (uid != null) {
        state = state.copyWith(firebaseUid: uid, clearError: true);
      }
      return uid;
    } catch (_) {
      state = state.copyWith(
        error: 'Cloud synchronization authentication failed.',
      );
      return null;
    }
  }

  /// Safely disconnects Google, clearing cloud auth state and turning cloud
  /// sync off while preserving all local financial records, local backups,
  /// and local profile/auto-backup prefs.
  Future<void> disconnect() async {
    state = state.copyWith(busy: true, clearError: true);
    try {
      await ref.read(googleAuthClientProvider).signOut();
    } finally {
      final prefs = ref.read(sharedPreferencesProvider);
      await prefs?.remove(kConnectedGoogleEmail);
      await prefs?.remove(kConnectedGoogleName);
      await prefs?.remove(kConnectedGooglePhoto);
      await prefs?.remove(kDriveAuthorized);
      // Turn cloud sync off (same key as kSyncEnabled in sync_controller.dart).
      // The phone keeps its data and remembers which account it synced with,
      // so connecting a different account can't silently upload this data
      // into it: the Cloud sync screen asks how to combine them first.
      await prefs?.setBool('cloud_sync_enabled', false);
      state = const GoogleAccountState();
    }
  }
}
