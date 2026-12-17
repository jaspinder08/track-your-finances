import 'package:cloud_firestore/cloud_firestore.dart';

import 'sync_engine.dart';

/// Shared records in `workspaces/{id}/records`. Each doc is one SQLite row
/// plus who changed it and when the server got it (the pull cursor).
class FirestoreRecordStore implements RecordStore {
  FirestoreRecordStore(this.workspaceId, [FirebaseFirestore? db])
    : _db = db ?? FirebaseFirestore.instance;
  final String workspaceId;
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _records =>
      _db.collection('workspaces').doc(workspaceId).collection('records');

  /// Doc ids can't contain `/`; row ids are uuids or plain names, so
  /// encoding only matters in rare cases.
  static String _docId(String table, String id) =>
      '$table~${Uri.encodeComponent(id)}';

  @override
  Future<void> put(List<SyncRecord> records) async {
    // Firestore allows 500 writes per batch.
    for (var i = 0; i < records.length; i += 400) {
      final batch = _db.batch();
      for (final r in records.skip(i).take(400)) {
        batch.set(_records.doc(_docId(r.table, r.id)), {
          't': r.table,
          'id': r.id,
          'row': r.row,
          'updatedAt': r.updatedAt.millisecondsSinceEpoch,
          'updatedBy': r.updatedBy,
          'deleted': r.deleted,
          'serverAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
  }

  @override
  Future<(List<SyncRecord>, int?)> changesSince(int? cursor) async {
    Query<Map<String, dynamic>> q = _records.orderBy('serverAt');
    if (cursor != null) {
      // ">=" so a write landing in the same millisecond isn't missed;
      // applying a record twice changes nothing.
      q = q.where(
        'serverAt',
        isGreaterThanOrEqualTo: Timestamp.fromMillisecondsSinceEpoch(cursor),
      );
    }
    final snap = await q.get();
    var next = cursor;
    final out = <SyncRecord>[];
    for (final doc in snap.docs) {
      final d = doc.data();
      final at = d['serverAt'];
      if (at is Timestamp) {
        final ms = at.millisecondsSinceEpoch;
        if (next == null || ms > next) next = ms;
      }
      out.add(
        SyncRecord(
          table: d['t'] as String,
          id: d['id'] as String,
          row: Map<String, Object?>.from(d['row'] as Map),
          updatedAt: DateTime.fromMillisecondsSinceEpoch(
            d['updatedAt'] as int,
            isUtc: true,
          ),
          updatedBy: d['updatedBy'] as String,
          deleted: d['deleted'] == true,
        ),
      );
    }
    return (out, next);
  }

  /// Fires when the other phone writes, so changes arrive in seconds.
  Stream<void> changes() => _records
      .orderBy('serverAt', descending: true)
      .limit(1)
      .snapshots()
      .map((_) {});
}
