import { describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, increment, orderBy, query, setDoc, updateDoc,
} from 'firebase/firestore';
import {
  CREATED_AT, CREATED_AT_OFF_BY_1US, HOUSEHOLD, LATER, useEmulator, wallet, without, wrongTypes,
} from './helpers.js';

const db = useEmulator();
const TYPES = {
  name: 'string',
  icon: 'string',
  initialBalance: 'integer',
  transactionsTotal: 'integer',
  isArchived: 'boolean',
  createdAt: 'timestamp',
};

describe('wallets: read', () => {
  const list = (client) => getDocs(query(collection(client, HOUSEHOLD, 'wallets'), orderBy('createdAt')));

  test('allowed: a member', async () => {
    await assertSucceeds(getDoc(doc(db.owner, HOUSEHOLD, 'wallets/cash')));
    await assertSucceeds(list(db.owner));
  });
  test('denied: another user', async () => {
    await assertFails(getDoc(doc(db.stranger, HOUSEHOLD, 'wallets/cash')));
    await assertFails(list(db.stranger));
  });
  test('denied: signed out', () => assertFails(getDoc(doc(db.signedOut, HOUSEHOLD, 'wallets/cash'))));
});

describe('wallets: create', () => {
  const create = (data, client = db.owner) => setDoc(doc(client, HOUSEHOLD, 'wallets/new'), data);

  test('allowed: a valid wallet', () => assertSucceeds(create(wallet())));
  test('allowed: a negative initial balance', () => assertSucceeds(create(wallet({ initialBalance: -500_000 }))));
  test('allowed: a field from a newer app', () => assertSucceeds(create(wallet({ future: 1 }))));

  test('denied: another user', () => assertFails(create(wallet(), db.stranger)));
  test('denied: signed out', () => assertFails(create(wallet(), db.signedOut)));
  test('denied: a total that is not zero', () => assertFails(create(wallet({ transactionsTotal: 1 }))));

  for (const field of Object.keys(TYPES)) {
    test(`denied: no ${field}`, () => assertFails(create(without(wallet(), field))));
  }
  for (const [title, field, value] of wrongTypes(TYPES)) {
    test(`denied: ${title}`, () => assertFails(create(wallet({ [field]: value }))));
  }
});

describe('wallets: update', () => {
  const update = (fields, client = db.owner) => updateDoc(doc(client, HOUSEHOLD, 'wallets/cash'), fields);

  test('allowed: the fields the app edits', () =>
    assertSucceeds(update({ name: 'Purse', icon: 'bag', initialBalance: -1, isArchived: true })));
  test('allowed: the same createdAt', () => assertSucceeds(update({ createdAt: CREATED_AT })));
  test('allowed: a field from a newer app', () => assertSucceeds(update({ future: 1 })));

  test('denied: another user', () => assertFails(update({ name: 'Mine' }, db.stranger)));
  test('denied: signed out', () => assertFails(update({ name: 'Mine' }, db.signedOut)));
  test('denied: another user moves the total', () =>
    assertFails(update({ transactionsTotal: increment(1) }, db.stranger)));
  test('denied: an increment by a fraction', () => assertFails(update({ transactionsTotal: increment(0.5) })));
  test('denied: changing createdAt', () => assertFails(update({ createdAt: LATER })));
  test('denied: createdAt off by 1µs', () => assertFails(update({ createdAt: CREATED_AT_OFF_BY_1US })));
  test('denied: a wallet that does not exist', () =>
    assertFails(updateDoc(doc(db.owner, HOUSEHOLD, 'wallets/nowhere'), { name: 'Ghost' })));

  for (const [title, field, value] of wrongTypes(TYPES)) {
    test(`denied: ${title}`, () => assertFails(update({ [field]: value })));
  }
});

test('wallets: delete denied, even for a member', () =>
  assertFails(deleteDoc(doc(db.owner, HOUSEHOLD, 'wallets/cash'))));
