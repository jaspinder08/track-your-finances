import 'dart:math';

import 'package:flutter/foundation.dart';

/// Couple Mode allows two people in one workspace.
const maxWorkspaceMembers = 2;

/// How long an invite code works after it's made.
const inviteLifetime = Duration(hours: 48);

/// A shared household: one workspace, at most [maxWorkspaceMembers] members.
@immutable
class Workspace {
  const Workspace({
    required this.id,
    required this.members,
    required this.names,
    required this.createdBy,
  });

  final String id;

  /// Firebase user ids, in join order.
  final List<String> members;

  /// Display name for each member id.
  final Map<String, String> names;
  final String createdBy;

  bool get isFull => members.length >= maxWorkspaceMembers;
  bool hasMember(String uid) => members.contains(uid);

  /// The other person, if they've joined.
  String? partnerOf(String uid) =>
      members.where((m) => m != uid).firstOrNull;
}

/// A one-time code that lets one person join a workspace.
@immutable
class Invite {
  const Invite({
    required this.code,
    required this.workspaceId,
    required this.createdBy,
    required this.expiresAt,
    this.usedBy,
  });

  final String code;
  final String workspaceId;
  final String createdBy;
  final DateTime expiresAt;
  final String? usedBy;

  bool isUsable(DateTime now) => usedBy == null && now.isBefore(expiresAt);
}

/// Why joining didn't work, in words for the person joining.
class JoinException implements Exception {
  const JoinException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Letters and digits that can't be mistaken for each other when read
/// aloud or typed (no 0/O, 1/I/L).
const _alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

/// An 8-character invite code, e.g. `K7QX-M2PD` without the dash.
/// 31^8 ≈ 850 billion codes, and each lives only 48 hours.
String newInviteCode([Random? random]) {
  final r = random ?? Random.secure();
  return String.fromCharCodes([
    for (var i = 0; i < 8; i++) _alphabet.codeUnitAt(r.nextInt(_alphabet.length)),
  ]);
}

/// Accepts what people type: any case, spaces and dashes.
String normalizeInviteCode(String raw) =>
    raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// Shown to people as `XXXX-XXXX`.
String formatInviteCode(String code) => code.length == 8
    ? '${code.substring(0, 4)}-${code.substring(4)}'
    : code;
