import { describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { collection, collectionGroup, deleteDoc, doc, getDoc, getDocs, setDoc } from 'firebase/firestore';
import { HOUSEHOLD, OWNER, useEmulator, wallet } from './helpers.js';

const db = useEmulator();

// The owner has access to everything the rules name, so only the path can be the reason here.
describe('paths no rule names are denied, even for the owner', () => {
  for (const path of [
    'settings/app',
    `${HOUSEHOLD}/notes/one`,
    `${HOUSEHOLD}/wallets/cash/history/one`,
    `users/${OWNER}/devices/one`,
  ]) {
    test(`denied: ${path}`, async () => {
      await db.seed({ [path]: { name: 'x' } });
      await assertFails(getDoc(doc(db.owner, path)));
      await assertFails(getDocs(collection(db.owner, path.slice(0, path.lastIndexOf('/')))));
      await assertFails(setDoc(doc(db.owner, path), { name: 'y' }));
      await assertFails(deleteDoc(doc(db.owner, path)));
    });
  }

  // A collection group query would read the wallets of every household.
  for (const name of ['wallets', 'categories', 'transactions', 'budgets', 'recurringRules']) {
    test(`denied: collection group ${name}`, () => assertFails(getDocs(collectionGroup(db.owner, name))));
  }

  test('allowed for comparison: a path next to them that has a rule', () =>
    assertSucceeds(setDoc(doc(db.owner, HOUSEHOLD, 'wallets/new'), wallet())));
});
