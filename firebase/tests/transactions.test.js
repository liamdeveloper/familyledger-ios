import assert from 'node:assert/strict';
import { beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, increment, orderBy, query, setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';
import {
  CREATED_AT, CREATED_AT_OFF_BY_1US, HOUSEHOLD, LATER, OWNER, PROJECT_ID, STRANGER, transaction, useEmulator, wallet,
  without, wrongTypes,
} from './helpers.js';

const db = useEmulator();
const TYPES = {
  amount: 'integer',
  kind: 'string',
  walletId: 'string',
  categoryId: 'string',
  date: 'timestamp',
  monthKey: 'string',
  note: 'string',
  createdAt: 'timestamp',
  updatedAt: 'timestamp',
};
const INVALID_MONTHS = ['2026-00', '2026-13', '2026-1', '26-12', '2026-12-01', 'x2026-12', '2026/12', '', '٢٠٢٦-١٢'];

const ref = (client, id = 'lunch') => doc(client, HOUSEHOLD, 'transactions', id);
const walletRef = (client, id) => doc(client, HOUSEHOLD, 'wallets', id);
const total = async (id) => (await getDoc(walletRef(db.owner, id))).data().transactionsTotal;
const exists = async (id = 'lunch') => (await getDoc(ref(db.owner, id))).exists();

// 'lunch' is an expense of 50.000đ from 'cash', already counted in the wallet.
beforeEach(() =>
  db.seed({
    [`${HOUSEHOLD}/transactions/lunch`]: transaction(),
    [`${HOUSEHOLD}/wallets/cash`]: wallet({ transactionsTotal: -50_000 }),
  }));

describe('transactions: read', () => {
  const month = (client) =>
    getDocs(query(
      collection(client, HOUSEHOLD, 'transactions'), where('monthKey', '==', '2026-12'), orderBy('date', 'desc'),
    ));

  test('allowed: a member', async () => {
    await assertSucceeds(getDoc(ref(db.owner)));
    assert.equal((await assertSucceeds(month(db.owner))).size, 1);
  });
  test('denied: another user', async () => {
    await assertFails(getDoc(ref(db.stranger)));
    await assertFails(month(db.stranger));
  });
  test('denied: signed out', () => assertFails(getDoc(ref(db.signedOut))));
});

describe('transactions: create', () => {
  const create = (data, client = db.owner) => setDoc(ref(client, 'new'), data);

  test('allowed: an expense and an income', async () => {
    await assertSucceeds(create(transaction({ kind: 'expense' })));
    await assertSucceeds(setDoc(ref(db.owner, 'pay'), transaction({ kind: 'income', note: 'December' })));
  });
  test('allowed: the smallest amount', () => assertSucceeds(create(transaction({ amount: 1 }))));
  test('allowed: a field from a newer app', () => assertSucceeds(create(transaction({ future: 1 }))));

  test('denied: another user', () => assertFails(create(transaction({ createdBy: STRANGER }), db.stranger)));
  test('denied: signed out', () => assertFails(create(transaction(), db.signedOut)));
  test('denied: in the name of someone else', () => assertFails(create(transaction({ createdBy: STRANGER }))));
  test('denied: createdBy null', () => assertFails(create(transaction({ createdBy: null }))));
  test('denied: an amount of zero', () => assertFails(create(transaction({ amount: 0 }))));
  test('denied: a negative amount', () => assertFails(create(transaction({ amount: -1 }))));
  test('denied: an unknown kind', () => assertFails(create(transaction({ kind: 'transfer' }))));

  for (const monthKey of INVALID_MONTHS) {
    test(`denied: monthKey "${monthKey}"`, () => assertFails(create(transaction({ monthKey }))));
  }
  for (const field of ['createdBy', ...Object.keys(TYPES)]) {
    test(`denied: no ${field}`, () => assertFails(create(without(transaction(), field))));
  }
  for (const [title, field, value] of wrongTypes(TYPES)) {
    test(`denied: ${title}`, () => assertFails(create(transaction({ [field]: value }))));
  }
});

describe('transactions: update', () => {
  const update = (fields, client = db.owner) => updateDoc(ref(client), fields);

  test('allowed: the fields the app edits', () =>
    assertSucceeds(update({
      amount: 60_000, kind: 'income', walletId: 'bank', categoryId: 'salary', date: LATER, monthKey: '2027-01',
      note: 'Edited', updatedAt: LATER,
    })));
  test('allowed: an edit without monthKey', () => assertSucceeds(update({ note: 'Edited', updatedAt: LATER })));
  test('allowed: the same createdAt and createdBy', () =>
    assertSucceeds(update({ createdAt: CREATED_AT, createdBy: OWNER })));

  test('denied: another user', () => assertFails(update({ note: 'Mine' }, db.stranger)));
  test('denied: signed out', () => assertFails(update({ note: 'Mine' }, db.signedOut)));
  test('denied: changing createdBy', () => assertFails(update({ createdBy: STRANGER })));
  test('denied: changing createdAt', () => assertFails(update({ createdAt: LATER })));
  test('denied: createdAt off by 1µs', () => assertFails(update({ createdAt: CREATED_AT_OFF_BY_1US })));
  test('denied: an amount of zero', () => assertFails(update({ amount: 0 })));
  test('denied: an unknown kind', () => assertFails(update({ kind: 'transfer' })));

  for (const monthKey of INVALID_MONTHS) {
    test(`denied: monthKey "${monthKey}"`, () => assertFails(update({ monthKey })));
  }
  for (const [title, field, value] of wrongTypes(TYPES)) {
    test(`denied: ${title}`, () => assertFails(update({ [field]: value })));
  }
});

describe('transactions: delete', () => {
  test('allowed: a member', async () => {
    await assertSucceeds(deleteDoc(ref(db.owner)));
    assert.equal(await exists(), false);
  });
  test('denied: another user', () => assertFails(deleteDoc(ref(db.stranger))));
  test('denied: signed out', () => assertFails(deleteDoc(ref(db.signedOut))));
  test('denied: a transaction that never existed', () => assertFails(deleteDoc(ref(db.owner, 'nowhere'))));
});

describe('transactions: batches with wallet increments', () => {
  const increase = (batch, client, id, amount) =>
    batch.update(walletRef(client, id), { transactionsTotal: increment(amount) });

  function deletion(client) {
    const batch = writeBatch(client);
    batch.delete(ref(client));
    increase(batch, client, 'cash', 50_000);
    return batch;
  }

  test('allowed: create', async () => {
    const batch = writeBatch(db.owner);
    batch.set(ref(db.owner, 'new'), transaction({ amount: 20_000 }));
    increase(batch, db.owner, 'cash', -20_000);
    await assertSucceeds(batch.commit());
    assert.equal(await total('cash'), -70_000);
  });

  test('allowed: edit the amount and move to another wallet', async () => {
    const batch = writeBatch(db.owner);
    batch.update(ref(db.owner), { amount: 70_000, walletId: 'bank', updatedAt: LATER });
    increase(batch, db.owner, 'cash', 50_000);
    increase(batch, db.owner, 'bank', -70_000);
    await assertSucceeds(batch.commit());
    assert.deepEqual([await total('cash'), await total('bank')], [0, -70_000]);
  });

  test('allowed: delete', async () => {
    await assertSucceeds(deletion(db.owner).commit());
    assert.deepEqual([await exists(), await total('cash')], [false, 0]);
  });

  test('denied: deleting again on another device leaves the balance alone', async () => {
    await assertSucceeds(deletion(db.owner).commit());
    await assertFails(deletion(db.ownersOtherDevice).commit());
    assert.equal(await total('cash'), 0);
  });

  test('denied: editing on another device after the delete leaves the balance alone', async () => {
    await assertSucceeds(deletion(db.owner).commit());
    const edit = writeBatch(db.ownersOtherDevice);
    edit.update(ref(db.ownersOtherDevice), { amount: 60_000, updatedAt: LATER });
    increase(edit, db.ownersOtherDevice, 'cash', -10_000);
    await assertFails(edit.commit());
    assert.deepEqual([await exists(), await total('cash')], [false, 0]);
  });

  test('denied: an invalid transaction takes its increment with it', async () => {
    const batch = writeBatch(db.owner);
    increase(batch, db.owner, 'cash', -1);
    batch.set(ref(db.owner, 'new'), transaction({ amount: 1.5 }));
    await assertFails(batch.commit());
    assert.deepEqual([await exists('new'), await total('cash')], [false, -50_000]);
  });

  test('denied: a wallet that does not exist takes the transaction with it', async () => {
    const batch = writeBatch(db.owner);
    batch.set(ref(db.owner, 'new'), transaction({ walletId: 'nowhere' }));
    increase(batch, db.owner, 'nowhere', -50_000);
    await assertFails(batch.commit());
    assert.equal(await exists('new'), false);
  });

  test('denied: another user', () => assertFails(deletion(db.stranger).commit()));
});

// JavaScript writes 50000.0 as an integer. A Kotlin `Double` stays a double even without a
// fraction, so this case needs the REST API, where the type is explicit.
describe('transactions: an amount stored as a double', () => {
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
  // The emulator accepts unsigned tokens.
  const token = `${encode({ alg: 'none', typ: 'JWT' })}.${encode({
    sub: OWNER, user_id: OWNER, aud: PROJECT_ID, iss: `https://securetoken.google.com/${PROJECT_ID}`,
    iat: 0, exp: 4_000_000_000, firebase: { sign_in_provider: 'anonymous' },
  })}.`;
  const timestamp = { timestampValue: '2026-12-23T00:00:00Z' };

  async function create(amount) {
    const base = `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${PROJECT_ID}/databases/(default)/documents`;
    const response = await fetch(`${base}/${HOUSEHOLD}/transactions?documentId=rest`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        fields: {
          amount,
          kind: { stringValue: 'expense' },
          walletId: { stringValue: 'cash' },
          categoryId: { stringValue: 'food' },
          date: timestamp,
          monthKey: { stringValue: '2026-12' },
          note: { stringValue: '' },
          createdBy: { stringValue: OWNER },
          createdAt: timestamp,
          updatedAt: timestamp,
        },
      }),
    });
    return response.status;
  }

  test('allowed: the integer 50000', async () => assert.equal(await create({ integerValue: '50000' }), 200));
  test('denied: the double 50000.0', async () => assert.equal(await create({ doubleValue: 50000 }), 403));
});
