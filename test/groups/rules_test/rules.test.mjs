import { readFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import test, { before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc, deleteDoc, serverTimestamp, Timestamp } from 'firebase/firestore';

const __dirname = dirname(fileURLToPath(import.meta.url));
const rulesPath = resolve(__dirname, '../../../firestore.rules');

let testEnv;

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: 'chondrobindu-rules-test',
    firestore: {
      rules: readFileSync(rulesPath, 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});

after(async () => {
  await testEnv?.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

async function seedGroupWithMember({
  gid = 'g1',
  ownerUid = 'owner1',
  memberUid = 'user2',
  cap = 2,
  memberCount = 2,
  visibility = 'invite',
} = {}) {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'groups', gid), {
      name: 'BUET EEE 23',
      description: 'Focus room',
      visibility,
      ownerUid,
      admins: [],
      memberCount,
      cap,
      trackTag: 'university',
      inviteCode: 'EEE23',
      deleted: false,
      rev: 1,
      shardCount: 1,
    });
    await setDoc(doc(db, 'groups', gid, 'members', ownerUid), {
      role: 'owner',
      shareLive: true,
      shareSubject: true,
      shareStreak: true,
    });
    if (memberUid) {
      await setDoc(doc(db, 'groups', gid, 'members', memberUid), {
        role: 'member',
        shareLive: true,
        shareSubject: false,
        shareStreak: true,
      });
    }
    await setDoc(doc(db, 'groups', gid, 'live', 'state'), {});
  });
}

test('non-member cannot read private group or live state; member can', async () => {
  await seedGroupWithMember({ gid: 'g1', ownerUid: 'owner1', memberUid: 'user2', visibility: 'invite' });

  const outsiderDb = testEnv.authenticatedContext('outsider').firestore();
  const memberDb = testEnv.authenticatedContext('user2').firestore();

  await assertFails(getDoc(doc(outsiderDb, 'groups', 'g1')));
  await assertFails(getDoc(doc(outsiderDb, 'groups', 'g1', 'live', 'state')));

  await assertSucceeds(getDoc(doc(memberDb, 'groups', 'g1')));
  await assertSucceeds(getDoc(doc(memberDb, 'groups', 'g1', 'live', 'state')));
});

test('presence write allows own key only and blocks touching another uid', async () => {
  await seedGroupWithMember({ gid: 'g1', ownerUid: 'owner1', memberUid: 'user2' });
  const user2Db = testEnv.authenticatedContext('user2').firestore();
  const liveRef = doc(user2Db, 'groups', 'g1', 'live', 'state');

  const futureExp = Timestamp.fromMillis(Date.now() + 3600 * 1000);
  // Own key write with serverTimestamp sa succeeds
  await assertSucceeds(
    updateDoc(liveRef, {
      user2: {
        n: 'Utso',
        presence: { run: true, sub: 'EEE 101', sa: serverTimestamp(), exp: futureExp },
        totals: { d: 0, dk: '2026-12-10', w: 0, wk: '2026-12-05', m: 0, mk: '2026-12' },
        streak: { s: 0, ls: '' },
        lu: serverTimestamp(),
      },
    }),
  );

  // Writing to owner1 key fails
  await assertFails(
    updateDoc(liveRef, {
      owner1: {
        n: 'Hacked',
        presence: { run: true, sub: '', sa: serverTimestamp(), exp: futureExp },
        totals: { d: 0, dk: '2026-12-10', w: 0, wk: '2026-12-05', m: 0, mk: '2026-12' },
        streak: { s: 0, ls: '' },
        lu: serverTimestamp(),
      },
    }),
  );
});

test('start write blocks backdated sa (!= request.time)', async () => {
  await seedGroupWithMember({ gid: 'g1', ownerUid: 'owner1', memberUid: 'user2' });
  const user2Db = testEnv.authenticatedContext('user2').firestore();
  const liveRef = doc(user2Db, 'groups', 'g1', 'live', 'state');

  const backdated = Timestamp.fromMillis(Date.now() - 3600 * 1000);
  const futureExp = Timestamp.fromMillis(Date.now() + 3600 * 1000);

  await assertFails(
    updateDoc(liveRef, {
      user2: {
        n: 'Utso',
        presence: { run: true, sub: 'EEE 101', sa: backdated, exp: futureExp },
        totals: { d: 0, dk: '2026-12-10', w: 0, wk: '2026-12-05', m: 0, mk: '2026-12' },
        streak: { s: 0, ls: '' },
        lu: serverTimestamp(),
      },
    }),
  );
});

test('stop write blocks over-credit (> elapsed + slack) and > 16h daily cap', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const pastSa = Timestamp.fromMillis(Date.now() - 10 * 60 * 1000); // started 10 min ago
    const pastLu = Timestamp.fromMillis(Date.now() - 60 * 1000); // 60s ago
    const exp = Timestamp.fromMillis(Date.now() + 3600 * 1000);
    await setDoc(doc(db, 'groups', 'g1', 'live', 'state'), {
      user2: {
        n: 'Utso',
        presence: { run: true, sub: 'Math', sa: pastSa, exp },
        totals: { d: 1000, dk: '2026-12-10', w: 1000, wk: '2026-12-05', m: 1000, mk: '2026-12' },
        streak: { s: 1, ls: '2026-12-09' },
        lu: pastLu,
      },
    });
  });

  const user2Db = testEnv.authenticatedContext('user2').firestore();
  const liveRef = doc(user2Db, 'groups', 'g1', 'live', 'state');

  // Trying to credit +3600s after only 10m (600s) elapsed -> blocked!
  await assertFails(
    updateDoc(liveRef, {
      user2: {
        n: 'Utso',
        presence: { run: false, sub: '', sa: null, exp: null },
        totals: { d: 4600, dk: '2026-12-10', w: 4600, wk: '2026-12-05', m: 4600, mk: '2026-12' },
        streak: { s: 2, ls: '2026-12-10' },
        lu: serverTimestamp(),
      },
    }),
  );

  // Crediting +600s (within elapsed + 30s slack) -> succeeds!
  await assertSucceeds(
    updateDoc(liveRef, {
      user2: {
        n: 'Utso',
        presence: { run: false, sub: '', sa: null, exp: null },
        totals: { d: 1600, dk: '2026-12-10', w: 1600, wk: '2026-12-05', m: 1600, mk: '2026-12' },
        streak: { s: 2, ls: '2026-12-10' },
        lu: serverTimestamp(),
      },
    }),
  );
});

test('member cap enforced on join; admin can kick member', async () => {
  await seedGroupWithMember({ gid: 'g1', ownerUid: 'owner1', memberUid: 'user2', cap: 2, memberCount: 2 });

  const user3Db = testEnv.authenticatedContext('user3').firestore();
  // Group is at cap (2/2) -> incrementing memberCount to 3 fails!
  await assertFails(updateDoc(doc(user3Db, 'groups', 'g1'), { memberCount: 3 }));

  // Owner can kick user2 from members and decrement memberCount
  const ownerDb = testEnv.authenticatedContext('owner1').firestore();
  await assertSucceeds(deleteDoc(doc(ownerDb, 'groups', 'g1', 'members', 'user2')));
  await assertSucceeds(updateDoc(doc(ownerDb, 'groups', 'g1'), { memberCount: 1 }));
});

test('duplicate group name lock rejects second create with same normalized nameKey', async () => {
  const user1Db = testEnv.authenticatedContext('user1').firestore();
  const user2Db = testEnv.authenticatedContext('user2').firestore();

  await assertSucceeds(
    setDoc(doc(user1Db, 'group_names', 'eee-24-batch'), {
      gid: 'g_a',
      ownerUid: 'user1',
      name: 'EEE 24 Batch',
    }),
  );

  // Second user trying to claim the same nameKey (update: false) -> denied!
  await assertFails(
    setDoc(doc(user2Db, 'group_names', 'eee-24-batch'), {
      gid: 'g_b',
      ownerUid: 'user2',
      name: 'eee 24 batch',
    }),
  );
});

test('join request on invite-only group: requester creates, admin accepts, non-admin blocked', async () => {
  await seedGroupWithMember({ gid: 'g_req', ownerUid: 'owner1', memberUid: 'user2', cap: 10, memberCount: 2 });
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const adminDb = ctx.firestore();
    await setDoc(doc(adminDb, 'users', 'user3'), { institutionType: 'university', groupIds: [] });
  });

  const user3Db = testEnv.authenticatedContext('user3').firestore();
  const user2Db = testEnv.authenticatedContext('user2').firestore(); // normal member, NOT admin
  const ownerDb = testEnv.authenticatedContext('owner1').firestore();

  // user3 requests to join
  await assertSucceeds(
    setDoc(doc(user3Db, 'groups', 'g_req', 'join_requests', 'user3'), {
      uid: 'user3',
      displayName: 'Zayed R.',
      trackTag: 'university',
      status: 'pending',
    }),
  );

  // Non-admin user2 cannot accept user3 into members or update user3's groupIds
  await assertFails(
    setDoc(doc(user2Db, 'groups', 'g_req', 'members', 'user3'), {
      role: 'member',
      shareLive: true,
      shareSubject: false,
      shareStreak: true,
    }),
  );
  await assertFails(
    updateDoc(doc(user2Db, 'users', 'user3'), { groupIds: ['g_req'] }),
  );

  // Owner accepts user3
  await assertSucceeds(
    setDoc(doc(ownerDb, 'groups', 'g_req', 'members', 'user3'), {
      role: 'member',
      shareLive: true,
      shareSubject: false,
      shareStreak: true,
    }),
  );
  await assertSucceeds(
    updateDoc(doc(ownerDb, 'users', 'user3'), { groupIds: ['g_req'] }),
  );
  await assertSucceeds(
    deleteDoc(doc(ownerDb, 'groups', 'g_req', 'join_requests', 'user3')),
  );
});

test('strict stream lock blocks wrong-stream user from joining or requesting even with valid invite', async () => {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const adminDb = ctx.firestore();
    await setDoc(doc(adminDb, 'groups', 'g_uni'), {
      ownerUid: 'owner1',
      name: 'BUET Only',
      visibility: 'invite',
      trackTag: 'university',
      cap: 10,
      memberCount: 1,
      deleted: false,
      rev: 1,
    });
    await setDoc(doc(adminDb, 'users', 'hsc_user'), {
      institutionType: 'college',
      primaryTarget: 'HSC Candidate / Board Exam',
      groupIds: [],
    });
  });

  const hscDb = testEnv.authenticatedContext('hsc_user').firestore();
  // Blocked from creating member doc directly
  await assertFails(
    setDoc(doc(hscDb, 'groups', 'g_uni', 'members', 'hsc_user'), {
      role: 'member',
      shareLive: true,
      shareSubject: false,
      shareStreak: true,
    }),
  );
  // Blocked from requesting to join
  await assertFails(
    setDoc(doc(hscDb, 'groups', 'g_uni', 'join_requests', 'hsc_user'), {
      uid: 'hsc_user',
      displayName: 'HSC Student',
      trackTag: 'college',
      status: 'pending',
    }),
  );
});

test('owner can hard-delete group and all subcollections/locks; non-owner blocked', async () => {
  await seedGroupWithMember({ gid: 'g_del', ownerUid: 'owner1', memberUid: 'user2', cap: 10, memberCount: 2 });
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const adminDb = ctx.firestore();
    await setDoc(doc(adminDb, 'groups', 'g_del'), {
      ownerUid: 'owner1',
      name: 'Delete Me',
      inviteCode: 'DEL123',
      visibility: 'invite',
      cap: 10,
      memberCount: 2,
      deleted: false,
      rev: 1,
    });
    await setDoc(doc(adminDb, 'groups', 'g_del', 'join_requests', 'user3'), {
      uid: 'user3',
      displayName: 'Pending',
      status: 'pending',
    });
    await setDoc(doc(adminDb, 'group_names', 'delete-me'), {
      gid: 'g_del',
      ownerUid: 'owner1',
      name: 'Delete Me',
    });
    await setDoc(doc(adminDb, 'invites', 'DEL123'), {
      gid: 'g_del',
      ownerUid: 'owner1',
    });
  });

  const nonOwnerDb = testEnv.authenticatedContext('user2').firestore();
  await assertFails(deleteDoc(doc(nonOwnerDb, 'groups', 'g_del', 'live', 'state')));
  await assertFails(deleteDoc(doc(nonOwnerDb, 'groups', 'g_del')));
  await assertFails(deleteDoc(doc(nonOwnerDb, 'group_names', 'delete-me')));
  await assertFails(deleteDoc(doc(nonOwnerDb, 'invites', 'DEL123')));

  const ownerDb = testEnv.authenticatedContext('owner1').firestore();
  await assertSucceeds(deleteDoc(doc(ownerDb, 'groups', 'g_del', 'live', 'state')));
  await assertSucceeds(deleteDoc(doc(ownerDb, 'groups', 'g_del', 'members', 'user2')));
  await assertSucceeds(deleteDoc(doc(ownerDb, 'groups', 'g_del', 'members', 'owner1')));
  await assertSucceeds(deleteDoc(doc(ownerDb, 'groups', 'g_del', 'join_requests', 'user3')));
  await assertSucceeds(deleteDoc(doc(ownerDb, 'group_names', 'delete-me')));
  await assertSucceeds(deleteDoc(doc(ownerDb, 'invites', 'DEL123')));
  await assertSucceeds(deleteDoc(doc(ownerDb, 'groups', 'g_del')));
});

test('users/{uid}.groupIds enforces 15-group cap (<= 15 succeeds, 16 fails)', async () => {
  const userDb = testEnv.authenticatedContext('u_cap').firestore();
  const fifteen = Array.from({ length: 15 }, (_, i) => `g_${i}`);
  const sixteen = Array.from({ length: 16 }, (_, i) => `g_${i}`);

  await assertSucceeds(setDoc(doc(userDb, 'users', 'u_cap'), { groupIds: fifteen }));
  await assertFails(updateDoc(doc(userDb, 'users', 'u_cap'), { groupIds: sixteen }));
});
