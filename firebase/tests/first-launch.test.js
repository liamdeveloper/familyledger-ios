import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { collection, doc, getDocs, writeBatch } from 'firebase/firestore';
import { category, CREATED_AT, household, HOUSEHOLD, OWNER, useEmulator, wallet } from './helpers.js';

const db = useEmulator();

// The same file the Swift tests compare the app's defaults with.
const defaults = JSON.parse(readFileSync(
  new URL('../../Packages/FamilyLedgerKit/Tests/LedgerCoreTests/Vectors/household-defaults.json', import.meta.url),
  'utf8',
));

/** Everything the first launch writes: household, user link, default wallet and categories. */
function firstLaunch(client, uid, { path = `households/${uid}-home`, categoryFields = {} } = {}) {
  const batch = writeBatch(client);
  batch.set(doc(client, path), household(uid, defaults.household));
  batch.set(doc(client, 'users', uid), { householdId: path.split('/')[1], createdAt: CREATED_AT });
  for (const item of defaults.wallets) {
    batch.set(doc(collection(client, path, 'wallets')), wallet(item));
  }
  const add = ({ children, ...fields }, parent = {}) => {
    const ref = doc(collection(client, path, 'categories'));
    batch.set(ref, category({ ...fields, ...parent, ...categoryFields }));
    for (const child of children) add(child, { parentId: ref.id });
  };
  for (const item of defaults.categories) add(item);
  return batch.commit();
}

describe('first launch: one batch', () => {
  test('allowed: household, user link, default wallet and 21 categories', async () => {
    await assertSucceeds(firstLaunch(db.newUser, 'carol'));
    const count = async (name) => (await getDocs(collection(db.newUser, 'households/carol-home', name))).size;
    assert.deepEqual([await count('wallets'), await count('categories')], [1, 21]);
  });

  test('denied: signed out', () => assertFails(firstLaunch(db.signedOut, 'carol')));
  test('denied: for another user', () => assertFails(firstLaunch(db.newUser, OWNER, { path: 'households/new' })));
  test("denied: over someone else's household", () =>
    assertFails(firstLaunch(db.newUser, 'carol', { path: HOUSEHOLD })));
  test('denied: parentId null in the default categories', () =>
    assertFails(firstLaunch(db.newUser, 'carol', { categoryFields: { parentId: null } })));

  test('denied: a wallet and a category without their household', async () => {
    for (const [name, data] of [['wallets', wallet()], ['categories', category()]]) {
      const batch = writeBatch(db.newUser);
      batch.set(doc(db.newUser, 'households/carol-home', name, 'new'), data);
      await assertFails(batch.commit());
    }
  });
});
