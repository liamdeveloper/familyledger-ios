import assert from 'node:assert/strict';
import { describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, deleteField, doc, getDoc, getDocs, setDoc, updateDoc } from 'firebase/firestore';
import { category, HOUSEHOLD, useEmulator, without, wrongTypes } from './helpers.js';

const db = useEmulator();
const TYPES = {
  name: 'string',
  kind: 'string',
  icon: 'string',
  colorHex: 'string',
  isDefault: 'boolean',
  isArchived: 'boolean',
};
/** Anything but a string. `null` is what Kotlin tends to write for a missing value. */
const INVALID_PARENTS = [null, 1, true, ['food'], { id: 'food' }];

describe('categories: read', () => {
  test('allowed: a member', async () => {
    await assertSucceeds(getDoc(doc(db.owner, HOUSEHOLD, 'categories/food')));
    await assertSucceeds(getDocs(collection(db.owner, HOUSEHOLD, 'categories')));
  });
  test('denied: another user', async () => {
    await assertFails(getDoc(doc(db.stranger, HOUSEHOLD, 'categories/food')));
    await assertFails(getDocs(collection(db.stranger, HOUSEHOLD, 'categories')));
  });
  test('denied: signed out', () => assertFails(getDoc(doc(db.signedOut, HOUSEHOLD, 'categories/food'))));
});

describe('categories: create', () => {
  const create = (data, client = db.owner) => setDoc(doc(client, HOUSEHOLD, 'categories/new'), data);

  test('allowed: an expense and an income category', async () => {
    await assertSucceeds(create(category({ kind: 'expense' })));
    await assertSucceeds(setDoc(doc(db.owner, HOUSEHOLD, 'categories/salary'), category({ kind: 'income' })));
  });
  test('allowed: no parentId', () => assertSucceeds(create(category())));
  test('allowed: a parentId that is a string', () => assertSucceeds(create(category({ parentId: 'food' }))));
  // Apps show such a category as top-level: two offline devices can produce it.
  test('allowed: a parentId that no category has', () => assertSucceeds(create(category({ parentId: 'nowhere' }))));
  test('allowed: a field from a newer app', () => assertSucceeds(create(category({ future: 1 }))));

  test('denied: another user', () => assertFails(create(category(), db.stranger)));
  test('denied: signed out', () => assertFails(create(category(), db.signedOut)));
  test('denied: an unknown kind', () => assertFails(create(category({ kind: 'transfer' }))));

  for (const parentId of INVALID_PARENTS) {
    test(`denied: parentId ${JSON.stringify(parentId)}`, () => assertFails(create(category({ parentId }))));
  }
  for (const field of Object.keys(TYPES)) {
    test(`denied: no ${field}`, () => assertFails(create(without(category(), field))));
  }
  for (const [title, field, value] of wrongTypes(TYPES)) {
    test(`denied: ${title}`, () => assertFails(create(category({ [field]: value }))));
  }
});

describe('categories: update', () => {
  const update = (id, fields, client = db.owner) => updateDoc(doc(client, HOUSEHOLD, 'categories', id), fields);
  const read = async (id) => (await getDoc(doc(db.owner, HOUSEHOLD, 'categories', id))).data();

  test('allowed: name, icon, color and hiding', () =>
    assertSucceeds(update('food', { name: 'Eating', icon: 'cart', colorHex: '#34C759', isArchived: true })));

  // The iOS edit writes every field, and deletes `parentId` of a top-level category each time.
  test('allowed: moving a child to the top level removes parentId', async () => {
    await assertSucceeds(update('coffee', { ...category({ name: 'Coffee' }), parentId: deleteField() }));
    assert.equal('parentId' in (await read('coffee')), false);
  });
  test('allowed: deleting a parentId that is not there', () =>
    assertSucceeds(update('food', { ...category(), parentId: deleteField() })));
  test('allowed: moving a category under a parent', async () => {
    await db.seed({ [`${HOUSEHOLD}/categories/tea`]: category({ name: 'Tea' }) });
    await assertSucceeds(update('tea', { parentId: 'food' }));
    assert.equal((await read('tea')).parentId, 'food');
  });
  test('allowed: an edit that leaves parentId out keeps it', async () => {
    await assertSucceeds(update('coffee', { name: 'Espresso' }));
    assert.equal((await read('coffee')).parentId, 'food');
  });

  test('denied: another user', () => assertFails(update('food', { name: 'Mine' }, db.stranger)));
  test('denied: signed out', () => assertFails(update('food', { name: 'Mine' }, db.signedOut)));
  test('denied: an unknown kind', () => assertFails(update('food', { kind: 'transfer' })));

  for (const parentId of INVALID_PARENTS) {
    test(`denied: parentId ${JSON.stringify(parentId)}`, async () => {
      await assertFails(update('coffee', { parentId }));
      await assertFails(update('food', { parentId }));
    });
  }
  for (const [title, field, value] of wrongTypes(TYPES)) {
    test(`denied: ${title}`, () => assertFails(update('food', { [field]: value })));
  }
});

test('categories: delete denied, even for a member', () =>
  assertFails(deleteDoc(doc(db.owner, HOUSEHOLD, 'categories/food'))));
