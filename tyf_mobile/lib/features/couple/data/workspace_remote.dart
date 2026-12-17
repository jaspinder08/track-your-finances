import 'package:cloud_firestore/cloud_firestore.dart';

import 'workspace.dart';

/// The cloud side of Couple Mode: workspaces and invites. Firestore in the
/// app; [InMemoryWorkspaceRemote] in tests. The checks here give friendly
/// errors; `firestore.rules` enforces the same limits on the server.
abstract class WorkspaceRemote {
  /// Makes a workspace with [uid] as its only member.
  Future<Workspace> create({required String uid, required String name});

  /// A fresh invite code for [workspace]. Only members can make one.
  Future<Invite> createInvite({
    required Workspace workspace,
    required String uid,
  });

  /// Joins with [code]. Throws [JoinException] if the code is wrong, used,
  /// expired, or the workspace already has two people.
  Future<Workspace> join({
    required String code,
    required String uid,
    required String name,
  });

  /// Removes [uid]. The last member to leave deletes the workspace and its
  /// shared records. Each phone keeps its own copy of the data either way.
  Future<void> leave({required String workspaceId, required String uid});

  /// For "Delete account": removes every invite [uid] made or used, then
  /// leaves [workspaceId] (deleting it and its records if [uid] is the
  /// last member). Records still shared with a partner stay for them.
  Future<void> deleteMyData({String? workspaceId, required String uid});

  /// The workspace as it changes (null once you're no longer in it).
  Stream<Workspace?> watch({required String workspaceId, required String uid});
}

class FirestoreWorkspaceRemote implements WorkspaceRemote {
  FirestoreWorkspaceRemote([FirebaseFirestore? db])
    : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _workspaces =>
      _db.collection('workspaces');
  CollectionReference<Map<String, dynamic>> get _invites =>
      _db.collection('invites');

  static Workspace _fromDoc(String id, Map<String, dynamic> d) => Workspace(
    id: id,
    members: List<String>.from(d['members'] as List),
    names: Map<String, String>.from(d['names'] as Map? ?? const {}),
    createdBy: d['createdBy'] as String,
  );

  @override
  Future<Workspace> create({required String uid, required String name}) async {
    final doc = _workspaces.doc();
    await doc.set({
      'members': [uid],
      'names': {uid: name},
      'createdBy': uid,
      'createdAt': FieldValue.serverTimestamp(),
      'joinCode': null,
    });
    return Workspace(
      id: doc.id,
      members: [uid],
      names: {uid: name},
      createdBy: uid,
    );
  }

  @override
  Future<Invite> createInvite({
    required Workspace workspace,
    required String uid,
  }) async {
    if (!workspace.hasMember(uid)) {
      throw const JoinException('Only members can invite.');
    }
    if (workspace.isFull) {
      throw const JoinException('Your workspace already has two people.');
    }
    final invite = Invite(
      code: newInviteCode(),
      workspaceId: workspace.id,
      createdBy: uid,
      expiresAt: DateTime.now().toUtc().add(inviteLifetime),
    );
    await _invites.doc(invite.code).set({
      'workspaceId': invite.workspaceId,
      'createdBy': uid,
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(invite.expiresAt),
      'usedBy': null,
    });
    return invite;
  }

  @override
  Future<Workspace> join({
    required String code,
    required String uid,
    required String name,
  }) async {
    final ref = _invites.doc(normalizeInviteCode(code));
    final snap = await ref.get();
    final d = snap.data();
    if (d == null) throw const JoinException('That code doesn’t exist.');
    if (d['usedBy'] != null) {
      throw const JoinException('That code has already been used.');
    }
    final expires = (d['expiresAt'] as Timestamp).toDate();
    if (!DateTime.now().isBefore(expires)) {
      throw const JoinException('That code has expired. Ask for a new one.');
    }
    final wsRef = _workspaces.doc(d['workspaceId'] as String);
    // One batch: the rules accept the workspace change only if the same
    // write marks this invite as used by this person.
    final batch = _db.batch()
      ..update(ref, {'usedBy': uid, 'usedAt': FieldValue.serverTimestamp()})
      ..update(wsRef, {
        'members': FieldValue.arrayUnion([uid]),
        'names.$uid': name,
        'joinCode': ref.id,
      });
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw const JoinException(
          'Couldn’t join. The workspace may already have two people.',
        );
      }
      rethrow;
    }
    final ws = await wsRef.get();
    return _fromDoc(ws.id, ws.data()!);
  }

  @override
  Future<void> leave({required String workspaceId, required String uid}) async {
    final ref = _workspaces.doc(workspaceId);
    final DocumentSnapshot<Map<String, dynamic>> snap;
    try {
      snap = await ref.get();
    } on FirebaseException catch (e) {
      // Already out of it (or it's gone): nothing left to remove.
      if (e.code == 'permission-denied') return;
      rethrow;
    }
    final d = snap.data();
    if (d == null) return;
    final members = List<String>.from(d['members'] as List);
    if (!members.contains(uid)) return;
    if (members.length <= 1) {
      // Firestore doesn't delete subcollections with their parent, so the
      // records go first, while the rules still see a member.
      await _deleteRecords(ref);
      await ref.delete();
    } else {
      await ref.update({
        'members': FieldValue.arrayRemove([uid]),
        'names.$uid': FieldValue.delete(),
      });
    }
  }

  Future<void> _deleteRecords(
    DocumentReference<Map<String, dynamic>> workspace,
  ) async {
    final records = workspace.collection('records');
    while (true) {
      final page = await records.limit(400).get();
      if (page.docs.isEmpty) return;
      final batch = _db.batch();
      for (final doc in page.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }

  @override
  Future<void> deleteMyData({String? workspaceId, required String uid}) async {
    for (final field in ['createdBy', 'usedBy']) {
      final mine = await _invites.where(field, isEqualTo: uid).get();
      for (final doc in mine.docs) {
        await doc.reference.delete();
      }
    }
    if (workspaceId != null) {
      await leave(workspaceId: workspaceId, uid: uid);
    }
  }

  @override
  Stream<Workspace?> watch({
    required String workspaceId,
    required String uid,
  }) => _workspaces
      .doc(workspaceId)
      .snapshots()
      .map((s) {
        final d = s.data();
        if (d == null) return null;
        final ws = _fromDoc(s.id, d);
        return ws.hasMember(uid) ? ws : null;
      })
      // After leaving, reads are refused: treat that as "not in it".
      .handleError((Object _) {}, test: (e) => e is FirebaseException);
}

/// Same rules as the server, kept in memory. For tests and previews.
class InMemoryWorkspaceRemote implements WorkspaceRemote {
  InMemoryWorkspaceRemote({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;
  final _workspaces = <String, Workspace>{};
  final _invites = <String, Invite>{};
  var _next = 0;

  @override
  Future<Workspace> create({required String uid, required String name}) async {
    final ws = Workspace(
      id: 'ws${_next++}',
      members: [uid],
      names: {uid: name},
      createdBy: uid,
    );
    return _workspaces[ws.id] = ws;
  }

  @override
  Future<Invite> createInvite({
    required Workspace workspace,
    required String uid,
  }) async {
    final ws = _workspaces[workspace.id]!;
    if (!ws.hasMember(uid)) {
      throw const JoinException('Only members can invite.');
    }
    if (ws.isFull) {
      throw const JoinException('Your workspace already has two people.');
    }
    final invite = Invite(
      code: newInviteCode(),
      workspaceId: ws.id,
      createdBy: uid,
      expiresAt: _clock().toUtc().add(inviteLifetime),
    );
    return _invites[invite.code] = invite;
  }

  @override
  Future<Workspace> join({
    required String code,
    required String uid,
    required String name,
  }) async {
    final invite = _invites[normalizeInviteCode(code)];
    if (invite == null) throw const JoinException('That code doesn’t exist.');
    if (invite.usedBy != null) {
      throw const JoinException('That code has already been used.');
    }
    if (!invite.isUsable(_clock().toUtc())) {
      throw const JoinException('That code has expired. Ask for a new one.');
    }
    final ws = _workspaces[invite.workspaceId];
    if (ws == null || ws.isFull || ws.hasMember(uid)) {
      throw const JoinException(
        'Couldn’t join. The workspace may already have two people.',
      );
    }
    _invites[invite.code] = Invite(
      code: invite.code,
      workspaceId: invite.workspaceId,
      createdBy: invite.createdBy,
      expiresAt: invite.expiresAt,
      usedBy: uid,
    );
    return _workspaces[ws.id] = Workspace(
      id: ws.id,
      members: [...ws.members, uid],
      names: {...ws.names, uid: name},
      createdBy: ws.createdBy,
    );
  }

  @override
  Future<void> leave({required String workspaceId, required String uid}) async {
    final ws = _workspaces[workspaceId];
    if (ws == null) return;
    final rest = [...ws.members]..remove(uid);
    if (rest.isEmpty) {
      _workspaces.remove(workspaceId);
    } else {
      _workspaces[workspaceId] = Workspace(
        id: ws.id,
        members: rest,
        names: {...ws.names}..remove(uid),
        createdBy: ws.createdBy,
      );
    }
  }

  @override
  Future<void> deleteMyData({String? workspaceId, required String uid}) async {
    _invites.removeWhere((_, i) => i.createdBy == uid || i.usedBy == uid);
    if (workspaceId != null) {
      await leave(workspaceId: workspaceId, uid: uid);
    }
  }

  /// Invite codes still stored (for tests).
  Iterable<String> get inviteCodes => _invites.keys;

  @override
  Stream<Workspace?> watch({
    required String workspaceId,
    required String uid,
  }) async* {
    final ws = _workspaces[workspaceId];
    yield ws != null && ws.hasMember(uid) ? ws : null;
  }
}
