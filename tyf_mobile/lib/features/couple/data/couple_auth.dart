import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../account/data/google_account_service.dart';

/// Who you are in the cloud. Only Couple Mode needs it: Personal Mode works
/// with no account at all.
abstract class CoupleAuth {
  /// The signed-in user's id, or null.
  String? get uid;

  /// Signs in with Google and returns the user id, or null if cancelled.
  Future<String?> signIn();
  Future<void> signOut();

  /// The cloud account left signed in on this phone, if any (starts
  /// Firebase to find out). Null when there's none.
  Future<String?> existingUid();

  /// Deletes the signed-in cloud account itself. Google may ask to sign in
  /// again first; returns false if that was cancelled.
  Future<bool> deleteAccount();
}

class FirebaseCoupleAuth implements CoupleAuth {
  FirebaseCoupleAuth(this._google);
  final GoogleAuthClient _google;

  /// Firebase starts only when Couple Mode is first used, so Personal Mode
  /// never talks to it.
  static Future<void> ensureInitialized() async {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
  }

  @override
  String? get uid =>
      Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser?.uid;

  @override
  Future<String?> signIn() async {
    await ensureInitialized();
    final existing = FirebaseAuth.instance.currentUser;
    if (existing != null) return existing.uid;
    // Reuse the Google account already on this phone; show the picker
    // only if there isn't one.
    final google = _google;
    final quiet = google is LiveGoogleAuthClient
        ? await google.signInQuietly()
        : null;
    final String? token;
    if (quiet?.idToken != null) {
      token = quiet!.idToken;
    } else {
      final account = await google.signIn();
      if (account == null) return null;
      token = account.idToken;
    }
    if (token == null) {
      throw StateError('Google didn’t return a sign-in token. Try again.');
    }
    final result = await FirebaseAuth.instance.signInWithCredential(
      GoogleAuthProvider.credential(idToken: token),
    );
    return result.user!.uid;
  }

  @override
  Future<void> signOut() async {
    if (Firebase.apps.isEmpty) return;
    await FirebaseAuth.instance.signOut();
  }

  @override
  Future<String?> existingUid() async {
    await ensureInitialized();
    return FirebaseAuth.instance.currentUser?.uid;
  }

  @override
  Future<bool> deleteAccount() async {
    await ensureInitialized();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return true;
    try {
      await user.delete();
    } on FirebaseAuthException catch (e) {
      if (e.code != 'requires-recent-login') rethrow;
      // Deleting needs a fresh sign-in: get a new Google token (quietly if
      // the account is already on this phone), then retry.
      final google = _google;
      final quiet = google is LiveGoogleAuthClient
          ? await google.signInQuietly()
          : null;
      final token = quiet?.idToken ?? (await google.signIn())?.idToken;
      if (token == null) return false;
      await user.reauthenticateWithCredential(
        GoogleAuthProvider.credential(idToken: token),
      );
      await user.delete();
    }
    await FirebaseAuth.instance.signOut();
    return true;
  }
}

/// For tests: signs in as [nextUid].
class FakeCoupleAuth implements CoupleAuth {
  FakeCoupleAuth({this.nextUid = 'me'});
  String? nextUid;
  String? _uid;

  @override
  String? get uid => _uid;

  @override
  Future<String?> signIn() async => _uid = nextUid;

  @override
  Future<void> signOut() async => _uid = null;

  @override
  Future<String?> existingUid() async => _uid;

  /// Set false to act as if the re-sign-in was cancelled.
  bool allowDelete = true;

  @override
  Future<bool> deleteAccount() async {
    if (!allowDelete) return false;
    _uid = null;
    return true;
  }
}
