import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'couple_controller.dart';

/// Who's in the shared space, for labels like "Added by Bani".
@immutable
class Members {
  const Members({this.me, this.names = const {}});

  /// This phone's member id; null in Personal Mode.
  final String? me;
  final Map<String, String> names;

  /// Only worth showing names once a partner has joined.
  bool get shared => me != null && names.length > 1;

  String? get partner => names.keys.where((id) => id != me).firstOrNull;

  /// "You", the partner's name, or null when there's nothing to say.
  /// Entries with no recorder were added here before they were uploaded.
  String? label(String? id) {
    if (!shared) return null;
    if (id == null || id == me) return 'You';
    return names[id] ?? 'Partner';
  }

  /// [id] counts as [member]? A missing recorder is this phone's user.
  bool isBy(String? id, String member) => (id ?? me) == member;
}

final membersProvider = Provider<Members>((ref) {
  final s = ref.watch(coupleProvider);
  if (!s.isCouple) return const Members();
  final ws = ref.watch(workspaceProvider).value;
  return Members(me: s.uid, names: ws?.names ?? const {});
});
