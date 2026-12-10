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
}
