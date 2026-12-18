// Run with: firebase emulators:exec --only firestore --project demo-hisabkitab "cd rules-tests && npm test"
const { test, before, after, beforeEach } = require('node:test');
const fs = require('node:fs');
const path = require('node:path');
const {
  initializeTestEnvironment, assertSucceeds, assertFails,
} = require('@firebase/rules-unit-testing');
const { doc, getDoc, setDoc, updateDoc, writeBatch, collection } = require('firebase/firestore');

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-hisabkitab',
    firestore: { rules: fs.readFileSync(path.join(__dirname, '..', 'firestore.rules'), 'utf8') },
  });
});
after(async () => { await env.cleanup(); });
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'groups/g1'), {
      name: 'Goa', emoji: '🏖️', createdBy: 'alice', memberUids: ['alice', 'bob'], inviteCode: 'ABCDEFGH',
    });
    await setDoc(doc(db, 'groups/g1/members/m1'), { name: 'Alice', uid: 'alice', isGuest: false });
  });
});

const validExpense = (over = {}) => ({
  description: 'Dinner', amount: 120000, category: 'food', payers: { m1: 120000 },
  splits: { m1: 120000 }, splitType: 'equal', rev: 1, deleted: false, ...over,
});

test('members can read their group; outsiders cannot', async () => {
  await assertSucceeds(getDoc(doc(env.authenticatedContext('alice').firestore(), 'groups/g1')));
  await assertFails(getDoc(doc(env.authenticatedContext('mallory').firestore(), 'groups/g1')));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'groups/g1')));
});

test('a user cannot add themselves to memberUids or change the invite code', async () => {
  const db = env.authenticatedContext('bob').firestore();
  await assertFails(updateDoc(doc(db, 'groups/g1'), { memberUids: ['alice', 'bob', 'mallory'] }));
  await assertFails(updateDoc(doc(db, 'groups/g1'), { inviteCode: 'ZZZZZZZZ' }));
  await assertSucceeds(updateDoc(doc(db, 'groups/g1'), { name: 'Goa 2027' }));
});

test('group + first member can be created in one offline batch', async () => {
  const db = env.authenticatedContext('carol').firestore();
  const b = writeBatch(db);
  b.set(doc(db, 'groups/g2'), {
    name: 'Trip', emoji: '✈️', createdBy: 'carol', memberUids: ['carol'], inviteCode: 'QWERTYUI',
  });
  b.set(doc(db, 'groups/g2/members/m1'), { name: 'Carol', uid: 'carol', isGuest: false });
  await assertSucceeds(b.commit());
});

test('cannot create a group listing someone else as a member', async () => {
  const db = env.authenticatedContext('carol').firestore();
  await assertFails(setDoc(doc(db, 'groups/g3'), {
    name: 'Sneaky', createdBy: 'carol', memberUids: ['carol', 'dave'], inviteCode: 'AAAAAAAA',
  }));
});

test('expense validation: positive int amount only, members only', async () => {
  const bob = env.authenticatedContext('bob').firestore();
  await assertSucceeds(setDoc(doc(bob, 'groups/g1/expenses/e1'), validExpense()));
  await assertFails(setDoc(doc(bob, 'groups/g1/expenses/e2'), validExpense({ amount: -5 })));
  await assertFails(setDoc(doc(bob, 'groups/g1/expenses/e3'), validExpense({ amount: 12.5 })));
  await assertFails(setDoc(doc(bob, 'groups/g1/expenses/e4'), validExpense({ amount: 2000000000 })));
  const mallory = env.authenticatedContext('mallory').firestore();
  await assertFails(setDoc(doc(mallory, 'groups/g1/expenses/e5'), validExpense()));
});

test('expenses cannot be hard-deleted and history is immutable', async () => {
  const bob = env.authenticatedContext('bob').firestore();
  await assertSucceeds(setDoc(doc(bob, 'groups/g1/expenses/e1'), validExpense()));
  await assertSucceeds(setDoc(doc(bob, 'groups/g1/expenses/e1/history/h1'), { action: 'created' }));
  await assertFails(updateDoc(doc(bob, 'groups/g1/expenses/e1/history/h1'), { action: 'edited' }));
  const { deleteDoc } = require('firebase/firestore');
  await assertFails(deleteDoc(doc(bob, 'groups/g1/expenses/e1')));
});

test('member uid cannot be changed from the client (claiming is server-side)', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'groups/g1/members/guest1'), { name: 'Rahul', uid: null, isGuest: true });
  });
  const bob = env.authenticatedContext('bob').firestore();
  await assertFails(updateDoc(doc(bob, 'groups/g1/members/guest1'), { uid: 'bob' }));
  await assertSucceeds(updateDoc(doc(bob, 'groups/g1/members/guest1'), { upiId: 'rahul@okaxis' }));
});

test('user profile is private to its owner', async () => {
  await assertSucceeds(setDoc(doc(env.authenticatedContext('alice').firestore(), 'users/alice'), { name: 'Alice' }));
  await assertFails(getDoc(doc(env.authenticatedContext('bob').firestore(), 'users/alice')));
});

test('rev must advance by exactly one on edit (stale offline edits are rejected)', async () => {
  const bob = env.authenticatedContext('bob').firestore();
  await assertSucceeds(setDoc(doc(bob, 'groups/g1/expenses/e1'), validExpense()));
  await assertFails(setDoc(doc(bob, 'groups/g1/expenses/e1'), validExpense({ rev: 1 })));   // same rev
  await assertFails(setDoc(doc(bob, 'groups/g1/expenses/e1'), validExpense({ rev: 3 })));   // skipped
  await assertSucceeds(setDoc(doc(bob, 'groups/g1/expenses/e1'), validExpense({ rev: 2, description: 'Edited' })));
  await assertSucceeds(updateDoc(doc(bob, 'groups/g1/expenses/e1'), { deleted: true, rev: 3 }));
  await assertFails(setDoc(doc(bob, 'groups/g1/expenses/e9'), validExpense({ rev: 2 })));   // create must be rev 1
});

test('clients cannot set or change the server-owned invalid flag', async () => {
  const bob = env.authenticatedContext('bob').firestore();
  await assertFails(setDoc(doc(bob, 'groups/g1/expenses/e1'), validExpense({ invalid: false })));
  await assertSucceeds(setDoc(doc(bob, 'groups/g1/expenses/e1'), validExpense()));
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), 'groups/g1/expenses/e1'), { invalid: true, invalidReason: 'x' });
  });
  await assertFails(updateDoc(doc(bob, 'groups/g1/expenses/e1'), { invalid: false, rev: 2 }));
  // a normal client rewrite that drops the flag (fixing the expense) is allowed
  await assertSucceeds(setDoc(doc(bob, 'groups/g1/expenses/e1'), validExpense({ rev: 2 })));
});

test('only the creator can archive; archived groups reject new expenses and payments', async () => {
  const bob = env.authenticatedContext('bob').firestore();
  const alice = env.authenticatedContext('alice').firestore();
  await assertFails(updateDoc(doc(bob, 'groups/g1'), { archived: true }));
  await assertSucceeds(updateDoc(doc(alice, 'groups/g1'), { archived: true }));
  await assertFails(setDoc(doc(bob, 'groups/g1/expenses/e1'), validExpense()));
  await assertFails(setDoc(doc(bob, 'groups/g1/settlements/s1'), {
    fromId: 'm1', toId: 'm2', amount: 100, method: 'cash', deleted: false,
  }));
  await assertFails(setDoc(doc(bob, 'groups/g1/members/new1'), { name: 'Late', uid: null, isGuest: true }));
  await assertSucceeds(getDoc(doc(bob, 'groups/g1')));                       // still readable
  await assertSucceeds(updateDoc(doc(alice, 'groups/g1'), { archived: false }));
  await assertSucceeds(setDoc(doc(bob, 'groups/g1/expenses/e1'), validExpense()));
});

test('settlements: validated, never hard-deleted', async () => {
  const bob = env.authenticatedContext('bob').firestore();
  const s = { fromId: 'm1', toId: 'm2', amount: 45000, method: 'upi', deleted: false };
  await assertSucceeds(setDoc(doc(bob, 'groups/g1/settlements/s1'), s));
  await assertFails(setDoc(doc(bob, 'groups/g1/settlements/s2'), { ...s, amount: 0 }));
  await assertFails(setDoc(doc(bob, 'groups/g1/settlements/s3'), { ...s, toId: 'm1' }));
  const { deleteDoc } = require('firebase/firestore');
  await assertFails(deleteDoc(doc(bob, 'groups/g1/settlements/s1')));
  await assertSucceeds(updateDoc(doc(bob, 'groups/g1/settlements/s1'), { deleted: true }));
});

test('member names are length-limited', async () => {
  const bob = env.authenticatedContext('bob').firestore();
  await assertFails(setDoc(doc(bob, 'groups/g1/members/x1'), { name: 'x'.repeat(61), uid: null, isGuest: true }));
  await assertFails(setDoc(doc(bob, 'groups/g1/members/x2'), { name: '', uid: null, isGuest: true }));
  await assertSucceeds(setDoc(doc(bob, 'groups/g1/members/x3'), { name: 'Rahul', uid: null, isGuest: true }));
});
