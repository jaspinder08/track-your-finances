import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../app/theme/theme_controller.dart';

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
    this.busy = false,
    this.error,
  });

  final String? email;
  final String? displayName;
  final String? photoUrl;
  final bool driveAuthorized;
  final bool busy;
  final String? error;

  bool get isConnected => email != null && email!.isNotEmpty;

  GoogleAccountState copyWith({
    String? email,
    String? displayName,
    String? photoUrl,
    bool? driveAuthorized,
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
    busy: busy ?? this.busy,
    error: clearError ? null : (error ?? this.error),
  );
}

/// Abstracts platform Google Sign-In so unit/widget tests can
/// substitute a deterministic fake without native OAuth dialogs.
abstract class GoogleAuthClient {
  Future<
    ({String email, String? displayName, String? photoUrl, String? idToken})?
  >
  signIn();
  Future<String?> authorizeDriveAccessToken({bool promptIfNeeded = true});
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

  /// The Google account already used on this phone (e.g. for Drive
  /// backups), without showing the account picker. Null if there isn't one.
  Future<({String email, String? displayName, String? idToken})?>
  signInQuietly() async {
    await _ensureInit();
    final acc = await GoogleSignIn.instance.attemptLightweightAuthentication();
    if (acc == null) return null;
    _account = acc;
    return (
      email: acc.email,
      displayName: acc.displayName,
      idToken: acc.authentication.idToken,
    );
  }

  @override
  Future<String?> authorizeDriveAccessToken({
    bool promptIfNeeded = true,
  }) async {
    await _ensureInit();
    final acc =
        _account ??
        await GoogleSignIn.instance.attemptLightweightAuthentication();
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
  Future<void> signOut() async {
    _account = null;
    try {
      await _ensureInit();
      await GoogleSignIn.instance.disconnect();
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
      await ref
          .read(sharedPreferencesProvider)
          ?.setBool(kDriveAuthorized, false);
      state = state.copyWith(
        driveAuthorized: false,
        error: 'Google Drive authorization is required.',
      );
      return null;
    }
  }

  /// Disconnects Google (Drive backups stop) while preserving all local
  /// financial records, local backups, and local profile/auto-backup prefs.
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
      state = const GoogleAccountState();
    }
  }
}
