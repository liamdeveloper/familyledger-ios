import { describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, setDoc, updateDoc } from 'firebase/firestore';
import { CREATED_AT, OWNER, STRANGER, useEmulator } from './helpers.js';

const db = useEmulator();
const link = (householdId) => ({ householdId, createdAt: CREATED_AT });

describe('users: read', () => {
  test('allowed: your own document', () => assertSucceeds(getDoc(doc(db.owner, 'users', OWNER))));

  // The app asks this at every launch, to decide whether to create a household.
  test('allowed: your own document before it exists', () =>
    assertSucceeds(getDoc(doc(db.newUser, 'users/carol'))));

  test("denied: someone else's document", () => assertFails(getDoc(doc(db.stranger, 'users', OWNER))));
  test('denied: signed out', () => assertFails(getDoc(doc(db.signedOut, 'users', OWNER))));
  test('denied: listing users', () => assertFails(getDocs(collection(db.owner, 'users'))));
});

describe('users: write', () => {
  test('allowed: creating a link to your household', async () => {
    await db.seed({ 'households/carol-home': { memberIds: ['carol'] } });
    await assertSucceeds(setDoc(doc(db.newUser, 'users/carol'), link('carol-home')));
  });

  test('allowed: updating the link to a household you belong to', () =>
    assertSucceeds(updateDoc(doc(db.owner, 'users', OWNER), link('alice-home'))));

  test("denied: creating a link to someone else's household", () =>
    assertFails(setDoc(doc(db.newUser, 'users/carol'), link('alice-home'))));

  test("denied: changing the link to someone else's household", () =>
    assertFails(updateDoc(doc(db.stranger, 'users', STRANGER), { householdId: 'alice-home' })));

  test('denied: a household that does not exist', () =>
    assertFails(setDoc(doc(db.newUser, 'users/carol'), link('nowhere'))));

  test('denied: no householdId', () =>
    assertFails(setDoc(doc(db.newUser, 'users/carol'), { createdAt: CREATED_AT })));

  test("denied: someone else's document, even with your own household in it", async () => {
    await assertFails(setDoc(doc(db.stranger, 'users/carol'), link('bob-home')));
    await assertFails(updateDoc(doc(db.stranger, 'users', OWNER), link('bob-home')));
  });

  test('denied: signed out', () => assertFails(setDoc(doc(db.signedOut, 'users/carol'), link('alice-home'))));
  test('denied: deleting your own document', () => assertFails(deleteDoc(doc(db.owner, 'users', OWNER))));
});
