import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/theme_controller.dart';
import '../../account/data/google_account_service.dart';
import '../../accounts/data/account.dart';
import '../../accounts/data/account_balances.dart';
import '../../accounts/data/account_repository.dart';
import '../../transactions/data/entry_repository.dart';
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
  ///
  /// [shareHistory] false ("Share from today"): entries before today stay
  /// on this phone. Each account's opening balance moves to today so
  /// balances still add up on both phones.
  Future<Invite?> invite({required String name, bool shareHistory = true}) =>
      _busy(() async {
        final uid = await _signIn();
        if (uid == null) return null;
        var ws = state.isCouple
            ? await _remote
                  .watch(workspaceId: state.workspaceId!, uid: uid)
                  .first
            : null;
        if (ws == null) {
          ws = await _remote.create(uid: uid, name: name);
          if (!shareHistory) await _startBalancesToday();
          await _claimAccounts(uid);
          await _save(ws.id, uid);
        }
        return _remote.createInvite(workspace: ws, uid: uid);
      });

  /// After joining with "start fresh": the joiner's own Bank account and
  /// Cash (named with [suffix]), so their spending isn't recorded in their
  /// partner's accounts. Skipped for a kind they already own.
  Future<void> addOwnAccounts(String suffix) async {
    final uid = state.uid;
    if (uid == null) return;
    final notifier = ref.read(accountsNotifierProvider.notifier);
    final mine = await ref.read(accountsNotifierProvider.future);
    for (final (name, type) in [
      ('Bank account', AccountType.bank),
      ('Cash', AccountType.cash),
    ]) {
      if (mine.any((a) => a.owner == uid && a.type == type)) continue;
      var label = '$name ($suffix)';
      for (var n = 2; notifier.nameTaken(label); n++) {
        label = '$name ($suffix $n)';
      }
      await notifier.add(name: label, type: type, owner: uid);
    }
  }

  /// Before sharing starts, every account belongs to whoever set it up;
  /// only accounts marked Joint later are shared money.
  Future<void> _claimAccounts(String uid) async {
    final notifier = ref.read(accountsNotifierProvider.notifier);
    for (final a in await ref.read(accountsNotifierProvider.future)) {
      if (a.owner == null) await notifier.save(a.copyWith(owner: uid));
    }
  }

  /// Opening balance of every account := its balance at the end of
  /// yesterday; from then on only entries from today count.
  Future<void> _startBalancesToday() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final entries = await ref.read(entriesProvider.future);
    final accounts = await ref.read(accountsNotifierProvider.future);
    final before = accountBalances(
      entries,
      today.subtract(const Duration(days: 1)),
      list: accounts,
      from: balancesFrom(prefs),
    );
    final notifier = ref.read(accountsNotifierProvider.notifier);
    for (final a in accounts) {
      final opening = before[a.name] ?? a.openingBalancePaise;
      if (opening != a.openingBalancePaise) {
        await notifier.save(a.copyWith(openingBalancePaise: opening));
      }
    }
    await prefs?.setString(
      kBalancesFrom,
      today.toIso8601String().substring(0, 10),
    );
  }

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

  /// "Delete account & cloud data": removes your invites, leaves the shared
  /// workspace (deleting it and its records if you're the last one in it),
  /// then deletes your cloud account. Everything on this phone stays as
  /// Personal data. Returns false if Google's re-sign-in was cancelled; the
  /// cloud data is gone by then, only the empty account is left.
  Future<bool> deleteAccount() => _busy(() async {
    final auth = ref.read(coupleAuthProvider);
    final uid = state.uid ?? await auth.existingUid();
    if (uid != null) {
      await _remote.deleteMyData(workspaceId: state.workspaceId, uid: uid);
    }
    await _save(null, null);
    return auth.deleteAccount();
  });
}
