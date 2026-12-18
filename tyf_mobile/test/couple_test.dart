import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tyf_mobile/app/theme/theme_controller.dart';
import 'package:tyf_mobile/features/accounts/data/account_repository.dart';
import 'package:tyf_mobile/features/couple/data/couple_auth.dart';
import 'package:tyf_mobile/features/couple/data/couple_controller.dart';
import 'package:tyf_mobile/features/couple/data/workspace.dart';
import 'package:tyf_mobile/features/couple/data/workspace_remote.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';

void main() {
  group('invite codes', () {
    test('are 8 unambiguous characters', () {
      final code = newInviteCode(Random(1));
      expect(code, hasLength(8));
      expect(code, matches(RegExp(r'^[A-HJKMNP-Z2-9]{8}$')));
    });

    test('typing is forgiving', () {
      expect(normalizeInviteCode(' k7qx-m2pd '), 'K7QXM2PD');
      expect(formatInviteCode('K7QXM2PD'), 'K7QX-M2PD');
    });
  });

  group('workspace rules', () {
    late DateTime now;
    late InMemoryWorkspaceRemote remote;
    setUp(() {
      now = DateTime.utc(2026, 12, 10);
      remote = InMemoryWorkspaceRemote(clock: () => now);
    });

    test('a partner joins once; a third person cannot', () async {
      final ws = await remote.create(uid: 'a', name: 'Aman');
      final invite = await remote.createInvite(workspace: ws, uid: 'a');
      final joined = await remote.join(
        code: invite.code,
        uid: 'b',
        name: 'Bani',
      );
      expect(joined.members, ['a', 'b']);
      expect(joined.partnerOf('a'), 'b');

      await expectLater(
        remote.join(code: invite.code, uid: 'c', name: 'C'),
        throwsA(isA<JoinException>()),
      );
      await expectLater(
        remote.createInvite(workspace: joined, uid: 'a'),
        throwsA(isA<JoinException>()),
      );
    });

    test('expired and unknown codes are refused', () async {
      final ws = await remote.create(uid: 'a', name: 'Aman');
      final invite = await remote.createInvite(workspace: ws, uid: 'a');
      now = now.add(inviteLifetime);
      await expectLater(
        remote.join(code: invite.code, uid: 'b', name: 'B'),
        throwsA(isA<JoinException>()),
      );
      await expectLater(
        remote.join(code: 'NOPE2345', uid: 'b', name: 'B'),
        throwsA(isA<JoinException>()),
      );
    });

    test('leaving keeps the partner; the last one out removes it', () async {
      final ws = await remote.create(uid: 'a', name: 'Aman');
      final invite = await remote.createInvite(workspace: ws, uid: 'a');
      await remote.join(code: invite.code, uid: 'b', name: 'Bani');
      await remote.leave(workspaceId: ws.id, uid: 'b');
      expect(
        (await remote.watch(workspaceId: ws.id, uid: 'a').first)!.members,
        ['a'],
      );
      await remote.leave(workspaceId: ws.id, uid: 'a');
      expect(await remote.watch(workspaceId: ws.id, uid: 'a').first, isNull);
    });

    test('a partner who left cannot rejoin with the old code', () async {
      final ws = await remote.create(uid: 'a', name: 'Aman');
      final invite = await remote.createInvite(workspace: ws, uid: 'a');
      await remote.join(code: invite.code, uid: 'b', name: 'Bani');
      await remote.leave(workspaceId: ws.id, uid: 'b');
      await expectLater(
        remote.join(code: invite.code, uid: 'b', name: 'Bani'),
        throwsA(isA<JoinException>()),
      );
    });

    test('deleting your data removes your invites and you', () async {
      final ws = await remote.create(uid: 'a', name: 'Aman');
      final invite = await remote.createInvite(workspace: ws, uid: 'a');
      await remote.join(code: invite.code, uid: 'b', name: 'Bani');
      await remote.deleteMyData(workspaceId: ws.id, uid: 'b');
      expect(remote.inviteCodes, isEmpty);
      expect(
        (await remote.watch(workspaceId: ws.id, uid: 'a').first)!.members,
        ['a'],
      );
      await remote.deleteMyData(workspaceId: ws.id, uid: 'a');
      expect(await remote.watch(workspaceId: ws.id, uid: 'a').first, isNull);
    });
  });

  test('Personal Mode by default; invite then join links two phones', () async {
    SharedPreferences.setMockInitialValues({});
    final remote = InMemoryWorkspaceRemote();

    Future<ProviderContainer> phone(String uid, {bool keepPrefs = true}) async {
      final prefs = keepPrefs ? await SharedPreferences.getInstance() : null;
      return ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          workspaceRemoteProvider.overrideWithValue(remote),
          coupleAuthProvider.overrideWithValue(FakeCoupleAuth(nextUid: uid)),
          accountRepositoryProvider.overrideWithValue(
            InMemoryAccountRepository(),
          ),
          entryRepositoryProvider.overrideWithValue(InMemoryEntryRepository()),
        ],
      );
    }

    final mine = await phone('a');
    addTearDown(mine.dispose);
    expect(mine.read(coupleProvider).isCouple, isFalse);

    final invite = await mine
        .read(coupleProvider.notifier)
        .invite(name: 'Aman');
    expect(invite, isNotNull);
    expect(mine.read(coupleProvider).isCouple, isTrue);

    // The partner's phone: its own (here, no) saved preferences.
    final theirs = await phone('b', keepPrefs: false);
    addTearDown(theirs.dispose);
    final ws = await theirs
        .read(coupleProvider.notifier)
        .join(code: invite!.code, name: 'Bani');
    expect(ws!.members, ['a', 'b']);

    await theirs.read(coupleProvider.notifier).leave();
    expect(theirs.read(coupleProvider).isCouple, isFalse);
  });

  test('Delete account leaves the workspace and signs out', () async {
    SharedPreferences.setMockInitialValues({});
    final remote = InMemoryWorkspaceRemote();
    final auth = FakeCoupleAuth(nextUid: 'a');
    final phone = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        workspaceRemoteProvider.overrideWithValue(remote),
        coupleAuthProvider.overrideWithValue(auth),
        accountRepositoryProvider.overrideWithValue(
          InMemoryAccountRepository(),
        ),
        entryRepositoryProvider.overrideWithValue(InMemoryEntryRepository()),
      ],
    );
    addTearDown(phone.dispose);
    await phone.read(coupleProvider.notifier).invite(name: 'Aman');
    final wsId = phone.read(coupleProvider).workspaceId!;

    final done = await phone.read(coupleProvider.notifier).deleteAccount();
    expect(done, isTrue);
    expect(phone.read(coupleProvider).isCouple, isFalse);
    expect(auth.uid, isNull);
    expect(remote.inviteCodes, isEmpty);
    expect(await remote.watch(workspaceId: wsId, uid: 'a').first, isNull);
  });
}
