import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/theme_controller.dart';
import '../../account/data/google_account_service.dart';
import 'couple_auth.dart';
import 'workspace.dart';
import 'workspace_remote.dart';

const kCoupleWorkspaceId = 'couple_workspace_id';
const kCoupleUid = 'couple_uid';

/// Personal (just you, offline, no account) or Couple (one shared
/// workspace with your partner).
@immutable
class CoupleState {
  const CoupleState({this.workspaceId, this.uid, this.busy = false});

  /// Set while you're in a shared workspace.
  final String? workspaceId;
  final String? uid;
  final bool busy;

  bool get isCouple => workspaceId != null && uid != null;

  CoupleState copyWith({bool? busy}) =>
      CoupleState(workspaceId: workspaceId, uid: uid, busy: busy ?? this.busy);
}

final coupleAuthProvider = Provider<CoupleAuth>(
  (ref) => FirebaseCoupleAuth(ref.watch(googleAuthClientProvider)),
);

final workspaceRemoteProvider = Provider<WorkspaceRemote>(
  (ref) => FirestoreWorkspaceRemote(),
);

final coupleProvider = NotifierProvider<CoupleController, CoupleState>(
  CoupleController.new,
);

/// The live workspace (members and names) while in Couple Mode.
final workspaceProvider = StreamProvider<Workspace?>((ref) {
  final s = ref.watch(coupleProvider);
  if (!s.isCouple) return Stream.value(null);
  return ref
      .watch(workspaceRemoteProvider)
      .watch(workspaceId: s.workspaceId!, uid: s.uid!);
});

/// Starting, inviting, joining and leaving. Every step that touches the
/// cloud signs in first; Personal Mode never does.
class CoupleController extends Notifier<CoupleState> {
  @override
  CoupleState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return CoupleState(
      workspaceId: prefs?.getString(kCoupleWorkspaceId),
      uid: prefs?.getString(kCoupleUid),
    );
  }

  WorkspaceRemote get _remote => ref.read(workspaceRemoteProvider);

  Future<T> _busy<T>(Future<T> Function() run) async {
    state = state.copyWith(busy: true);
    try {
      return await run();
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  Future<String?> _signIn() => ref.read(coupleAuthProvider).signIn();

  Future<void> _save(String? workspaceId, String? uid) async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (workspaceId == null) {
      await prefs?.remove(kCoupleWorkspaceId);
    } else {
      await prefs?.setString(kCoupleWorkspaceId, workspaceId);
    }
    if (uid == null) {
      await prefs?.remove(kCoupleUid);
    } else {
      await prefs?.setString(kCoupleUid, uid);
    }
    state = CoupleState(workspaceId: workspaceId, uid: uid);
  }

  /// Makes your workspace (if you don't have one) and an invite code for
  /// your partner. Null if sign-in was cancelled.
  Future<Invite?> invite({required String name}) => _busy(() async {
    final uid = await _signIn();
    if (uid == null) return null;
    var ws = state.isCouple
        ? await _remote
              .watch(workspaceId: state.workspaceId!, uid: uid)
              .first
        : null;
    if (ws == null) {
      ws = await _remote.create(uid: uid, name: name);
      await _save(ws.id, uid);
    }
    return _remote.createInvite(workspace: ws, uid: uid);
  });

  /// Joins your partner's workspace with their code. Null if sign-in was
  /// cancelled; throws [JoinException] with a reason otherwise.
  Future<Workspace?> join({required String code, required String name}) =>
      _busy(() async {
        if (state.isCouple) {
          throw const JoinException(
            'You’re already sharing. Disconnect first to join another.',
          );
        }
        final uid = await _signIn();
        if (uid == null) return null;
        final ws = await _remote.join(code: code, uid: uid, name: name);
        await _save(ws.id, uid);
        return ws;
      });

  /// Stops sharing. This phone keeps everything recorded so far as its
  /// own Personal data.
  Future<void> leave() => _busy(() async {
    final s = state;
    if (!s.isCouple) return;
    await _remote.leave(workspaceId: s.workspaceId!, uid: s.uid!);
    await _save(null, null);
  });
}
