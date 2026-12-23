import { describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, query, setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';
import {
  category, CREATED_AT, CREATED_AT_OFF_BY_1US, household, HOUSEHOLD, LATER, OWNER, STRANGER, useEmulator, without,
  wrongTypes,
} from './helpers.js';

const db = useEmulator();
const TYPES = { name: 'string', currencyCode: 'string', createdAt: 'timestamp' };

describe('households: read', () => {
  test('allowed: a member', () => assertSucceeds(getDoc(doc(db.owner, HOUSEHOLD))));

  test('allowed: listing only the households you belong to', () =>
    assertSucceeds(getDocs(query(collection(db.owner, 'households'), where('memberIds', 'array-contains', OWNER)))));

  test('denied: another user', () => assertFails(getDoc(doc(db.stranger, HOUSEHOLD))));
  test('denied: signed out', () => assertFails(getDoc(doc(db.signedOut, HOUSEHOLD))));
  test('denied: listing every household', () => assertFails(getDocs(collection(db.owner, 'households'))));
});

describe('households: create', () => {
  const create = (data, client = db.newUser) => setDoc(doc(client, 'households/new'), data);

  test('allowed: owned by its creator, the only member', () => assertSucceeds(create(household('carol'))));
  test('allowed: a field from a newer app', () => assertSucceeds(create(household('carol', { future: 1 }))));

  test('denied: signed out', () => assertFails(create(household('carol'), db.signedOut)));
  test('denied: owned by someone else', () => assertFails(create(household('carol', { ownerId: OWNER }))));
  test('denied: for someone else', () => assertFails(create(household(OWNER))));

  for (const memberIds of [[], [OWNER], ['carol', OWNER], 'carol', null]) {
    test(`denied: memberIds ${JSON.stringify(memberIds)}`, () => assertFails(create(household('carol', { memberIds }))));
  }
  for (const field of ['ownerId', 'memberIds', ...Object.keys(TYPES)]) {
    test(`denied: no ${field}`, () => assertFails(create(without(household('carol'), field))));
  }
  for (const [title, field, value] of wrongTypes(TYPES)) {
    test(`denied: ${title}`, () => assertFails(create(household('carol', { [field]: value }))));
  }
});

describe('households: update', () => {
  const update = (fields, client = db.owner) => updateDoc(doc(client, HOUSEHOLD), fields);

  test('allowed: a member changes the name and the currency', () =>
    assertSucceeds(update({ name: 'Home', currencyCode: 'USD' })));

  test('denied: another user', () => assertFails(update({ name: 'Mine' }, db.stranger)));
  test('denied: signed out', () => assertFails(update({ name: 'Mine' }, db.signedOut)));
  test('denied: changing the owner', () => assertFails(update({ ownerId: STRANGER })));
  test('denied: adding a member', () => assertFails(update({ memberIds: [OWNER, STRANGER] })));
  test('denied: changing createdAt', () => assertFails(update({ createdAt: LATER })));
  test('denied: createdAt off by 1µs', () => assertFails(update({ createdAt: CREATED_AT_OFF_BY_1US })));

  for (const [title, field, value] of wrongTypes(TYPES)) {
    test(`denied: ${title}`, () => assertFails(update({ [field]: value })));
  }
});

describe('households: taking over', () => {
  test('denied: adding yourself as a member', () =>
    assertFails(updateDoc(doc(db.stranger, HOUSEHOLD), { memberIds: [OWNER, STRANGER] })));

  // The rules of the other documents look at the household as it is after the batch.
  test('denied: adding yourself in the same batch as a write to the household', async () => {
    const batch = writeBatch(db.stranger);
    batch.update(doc(db.stranger, HOUSEHOLD), { memberIds: [OWNER, STRANGER] });
    batch.set(doc(db.stranger, HOUSEHOLD, 'categories/new'), category());
    await assertFails(batch.commit());
  });

  test('denied: creating the household again as your own', () =>
    assertFails(setDoc(doc(db.stranger, HOUSEHOLD), household(STRANGER, { createdAt: CREATED_AT }))));
});

test('households: delete denied, even for the owner', () => assertFails(deleteDoc(doc(db.owner, HOUSEHOLD))));
