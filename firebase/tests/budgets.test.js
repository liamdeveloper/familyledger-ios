import assert from 'node:assert/strict';
import { beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, setDoc, updateDoc } from 'firebase/firestore';
import { budget, HOUSEHOLD, LATER, OTHER_HOUSEHOLD, useEmulator, without, wrongTypes } from './helpers.js';

const db = useEmulator();
const TYPES = {
  categoryId: 'string',
  monthKey: 'string',
  limit: 'integer',
  isRemoved: 'boolean',
  updatedAt: 'timestamp',
};
const DECEMBER = `${HOUSEHOLD}/budgets/food_2026-12`;
/** How the apps write a budget, whether it exists or not. */
const save = (data, { path = DECEMBER, client = db.owner } = {}) => setDoc(doc(client, path), data, { merge: true });

describe('budgets: read', () => {
  beforeEach(() => db.seed({ [DECEMBER]: budget() }));

  test('allowed: a member', async () => {
    await assertSucceeds(getDoc(doc(db.owner, DECEMBER)));
    await assertSucceeds(getDocs(collection(db.owner, HOUSEHOLD, 'budgets')));
  });
  test('denied: another user', async () => {
    await assertFails(getDoc(doc(db.stranger, DECEMBER)));
    await assertFails(getDocs(collection(db.stranger, HOUSEHOLD, 'budgets')));
  });
  test('denied: signed out', () => assertFails(getDoc(doc(db.signedOut, DECEMBER))));
});

describe('budgets: create', () => {
  test('allowed: a limit', () => assertSucceeds(save(budget())));
  // The month in which a budget from an earlier month ends.
  test('allowed: a removed budget', () => assertSucceeds(save(budget({ isRemoved: true }))));
  test('allowed: the smallest limit', () => assertSucceeds(save(budget({ limit: 1 }))));
  // Category IDs are opaque: an underscore in one is nothing special.
  test('allowed: a category ID with an underscore', () =>
    assertSucceeds(save(budget({ categoryId: 'a_b' }), { path: `${HOUSEHOLD}/budgets/a_b_2026-12` })));
  test('allowed: a field from a newer app', () => assertSucceeds(save(budget({ future: 1 }))));

  test('denied: another user', () => assertFails(save(budget(), { client: db.stranger })));
  test('denied: signed out', () => assertFails(save(budget(), { client: db.signedOut })));
  test('denied: a household of someone else', () =>
    assertFails(save(budget(), { path: `${OTHER_HOUSEHOLD}/budgets/food_2026-12` })));

  for (const id of ['food_2027-01', 'coffee_2026-12', 'Food_2026-12', 'food-2026-12', 'food2026-12', '2026-12_food', 'food_2026-12_', 'random']) {
    test(`denied: the ID ${id}`, () => assertFails(save(budget(), { path: `${HOUSEHOLD}/budgets/${id}` })));
  }
  for (const monthKey of ['2026-13', '2026-00', '2026-1', '26-12', '2026/12', '2026-12-01', ' 2026-12', '']) {
    test(`denied: the month "${monthKey}"`, () =>
      // A slash would make another path, so that ID is written without it.
      assertFails(save(budget({ monthKey }), { path: `${HOUSEHOLD}/budgets/food_${monthKey.replace('/', '-')}` })));
  }
  for (const limit of [0, -1]) {
    test(`denied: a limit of ${limit}`, () => assertFails(save(budget({ limit }))));
  }
  for (const field of Object.keys(TYPES)) {
    test(`denied: no ${field}`, () => assertFails(save(without(budget(), field))));
  }
  for (const [title, field, value] of wrongTypes(TYPES)) {
    test(`denied: ${title}`, () => assertFails(save(budget({ [field]: value }))));
  }
});

describe('budgets: update', () => {
  beforeEach(() => db.seed({ [DECEMBER]: budget({ future: 1 }) }));
  const read = async () => (await getDoc(doc(db.owner, DECEMBER))).data();

  test('allowed: another limit, and a field from a newer app stays', async () => {
    await assertSucceeds(save(budget({ limit: 3_000_000, updatedAt: LATER })));
    const stored = await read();
    assert.equal(stored.limit, 3_000_000);
    assert.equal(stored.future, 1);
  });
  test('allowed: removing it and setting it again', async () => {
    await assertSucceeds(save(budget({ isRemoved: true })));
    assert.equal((await read()).limit, 2_000_000);
    await assertSucceeds(save(budget({ limit: 500_000 })));
    assert.equal((await read()).isRemoved, false);
  });

  test('denied: another user', () => assertFails(save(budget({ limit: 1 }), { client: db.stranger })));
  test('denied: signed out', () => assertFails(save(budget({ limit: 1 }), { client: db.signedOut })));
  test('denied: another category or month under the same ID', async () => {
    await assertFails(updateDoc(doc(db.owner, DECEMBER), { categoryId: 'coffee' }));
    await assertFails(updateDoc(doc(db.owner, DECEMBER), { monthKey: '2027-01' }));
  });
  test('denied: a limit of 0', () => assertFails(save(budget({ limit: 0, isRemoved: true }))));
  for (const [title, field, value] of wrongTypes(TYPES)) {
    test(`denied: ${title}`, () => assertFails(save(budget({ [field]: value }))));
  }
});

test('budgets: delete denied, even for a member', async () => {
  await db.seed({ [DECEMBER]: budget() });
  await assertFails(deleteDoc(doc(db.owner, DECEMBER)));
});
