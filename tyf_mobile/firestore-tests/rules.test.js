// Security rules for Couple Mode, run against the Firestore emulator.
// Run: cd firestore-tests && npm install && npm test   (needs Java 11+)
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  arrayUnion,
  doc,
  collection,
  deleteDoc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  where,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

let env;
const WS = 'ws1';
const hours = (h) => Timestamp.fromMillis(Date.now() + h * 3600 * 1000);

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-tyf',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  // A workspace of one (Aman) with an unused invite.
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'workspaces', WS), {
      members: ['a'],
      names: { a: 'Aman' },
      createdBy: 'a',
      createdAt: serverTimestamp(),
      joinCode: null,
    });
    await setDoc(doc(db, 'invites', 'ABCD2345'), {
      workspaceId: WS,
      createdBy: 'a',
      createdAt: serverTimestamp(),
      expiresAt: hours(48),
      usedBy: null,
    });
    await setDoc(doc(db, 'workspaces', WS, 'records', 'r1'), { x: 1 });
  });
});

const as = (uid) => env.authenticatedContext(uid).firestore();

function joinBatch(db, uid, code = 'ABCD2345') {
  return writeBatch(db)
    .update(doc(db, 'invites', code), { usedBy: uid, usedAt: serverTimestamp() })
    .update(doc(db, 'workspaces', WS), {
      members: arrayUnion(uid),
      [`names.${uid}`]: uid.toUpperCase(),
      joinCode: code,
    });
}

test('strangers and signed-out users see nothing', async () => {
  await assertFails(getDoc(doc(as('z'), 'workspaces', WS)));
  await assertFails(getDoc(doc(as('z'), 'workspaces', WS, 'records', 'r1')));
  await assertFails(
    getDoc(doc(env.unauthenticatedContext().firestore(), 'invites', 'ABCD2345')),
  );
});

test('a member reads and writes shared records', async () => {
  await assertSucceeds(getDoc(doc(as('a'), 'workspaces', WS, 'records', 'r1')));
  await assertSucceeds(setDoc(doc(as('a'), 'workspaces', WS, 'records', 'r2'), { y: 2 }));
});

test('a partner joins with a valid invite, then sees the records', async () => {
  await assertSucceeds(joinBatch(as('b'), 'b').commit());
  await assertSucceeds(getDoc(doc(as('b'), 'workspaces', WS, 'records', 'r1')));
});

test('joining without using the invite in the same write is refused', async () => {
  const db = as('b');
  await assertFails(
    updateDoc(doc(db, 'workspaces', WS), {
      members: arrayUnion('b'),
      'names.b': 'B',
      joinCode: 'ABCD2345',
    }),
  );
});

test('a used invite cannot let a third person in', async () => {
  await assertSucceeds(joinBatch(as('b'), 'b').commit());
  await assertFails(joinBatch(as('c'), 'c').commit());
});

test('a workspace of two refuses even a fresh invite', async () => {
  await assertSucceeds(joinBatch(as('b'), 'b').commit());
  await env.withSecurityRulesDisabled((ctx) =>
    setDoc(doc(ctx.firestore(), 'invites', 'WXYZ6789'), {
      workspaceId: WS,
      createdBy: 'a',
      createdAt: serverTimestamp(),
      expiresAt: hours(48),
      usedBy: null,
    }),
  );
  await assertFails(joinBatch(as('c'), 'c', 'WXYZ6789').commit());
});

test('members cannot create invites once the workspace is full', async () => {
  await assertSucceeds(joinBatch(as('b'), 'b').commit());
  await assertFails(
    setDoc(doc(as('a'), 'invites', 'QRST2345'), {
      workspaceId: WS,
      createdBy: 'a',
      createdAt: serverTimestamp(),
      expiresAt: hours(24),
      usedBy: null,
    }),
  );
});

test('an expired invite is refused', async () => {
  await env.withSecurityRulesDisabled((ctx) =>
    updateDoc(doc(ctx.firestore(), 'invites', 'ABCD2345'), { expiresAt: hours(-1) }),
  );
  await assertFails(joinBatch(as('b'), 'b').commit());
});

test('a phone clock a few minutes ahead still makes a valid invite', async () => {
  await assertSucceeds(
    setDoc(doc(as('a'), 'invites', 'SKEW2345'), {
      workspaceId: WS,
      createdBy: 'a',
      createdAt: serverTimestamp(),
      expiresAt: Timestamp.fromMillis(Date.now() + 48 * 3600 * 1000 + 5 * 60 * 1000),
      usedBy: null,
    }),
  );
});

test('invites cannot last longer than 48 hours', async () => {
  await assertFails(
    setDoc(doc(as('a'), 'invites', 'LONG2345'), {
      workspaceId: WS,
      createdBy: 'a',
      createdAt: serverTimestamp(),
      expiresAt: hours(24 * 30),
      usedBy: null,
    }),
  );
});

test('you can leave, but cannot remove your partner', async () => {
  await assertSucceeds(joinBatch(as('b'), 'b').commit());
  await assertFails(
    updateDoc(doc(as('a'), 'workspaces', WS), { members: ['a'], names: { a: 'Aman' } }),
  );
  await assertSucceeds(
    updateDoc(doc(as('b'), 'workspaces', WS), { members: ['a'], names: { a: 'Aman' } }),
  );
  await assertFails(getDoc(doc(as('b'), 'workspaces', WS, 'records', 'r1')));
});

test('a partner who left cannot rejoin with their old invite', async () => {
  await assertSucceeds(joinBatch(as('b'), 'b').commit());
  await assertSucceeds(
    updateDoc(doc(as('b'), 'workspaces', WS), { members: ['a'], names: { a: 'Aman' } }),
  );
  // Replaying the join alone: the invite already says usedBy b.
  await assertFails(
    updateDoc(doc(as('b'), 'workspaces', WS), {
      members: arrayUnion('b'),
      'names.b': 'B',
      joinCode: 'ABCD2345',
    }),
  );
  // Replaying the whole batch: the invite is no longer unused.
  await assertFails(joinBatch(as('b'), 'b').commit());
});

test('you can list and delete only your own invites', async () => {
  await assertSucceeds(
    getDocs(query(collection(as('a'), 'invites'), where('createdBy', '==', 'a'))),
  );
  await assertFails(getDocs(collection(as('z'), 'invites')));
  await assertFails(
    getDocs(query(collection(as('z'), 'invites'), where('createdBy', '==', 'a'))),
  );
  await assertFails(deleteDoc(doc(as('z'), 'invites', 'ABCD2345')));
  await assertSucceeds(deleteDoc(doc(as('a'), 'invites', 'ABCD2345')));
});

test('the last member can delete the records and then the workspace', async () => {
  await assertSucceeds(deleteDoc(doc(as('a'), 'workspaces', WS, 'records', 'r1')));
  await assertSucceeds(deleteDoc(doc(as('a'), 'workspaces', WS)));
});
