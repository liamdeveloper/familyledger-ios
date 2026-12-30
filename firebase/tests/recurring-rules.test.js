import assert from 'node:assert/strict';
import { beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, deleteField, doc, getDoc, getDocs, increment, setDoc, updateDoc, writeBatch,
} from 'firebase/firestore';
import {
  CREATED_AT_OFF_BY_1US, HOUSEHOLD, LATER, OTHER_HOUSEHOLD, recurringRule, STRANGER, transaction, useEmulator, without,
  wrongTypes,
} from './helpers.js';

const db = useEmulator();
const TYPES = {
  amount: 'integer',
  kind: 'string',
  walletId: 'string',
  categoryId: 'string',
  note: 'string',
  frequency: 'string',
  startDay: 'string',
  isArchived: 'boolean',
  createdBy: 'string',
  createdAt: 'timestamp',
  updatedAt: 'timestamp',
};
const DAY_TYPE = { endDay: 'string' };
const NOT_DAYS = ['2026-13-01', '2026-00-01', '2026-12-00', '2026-12-32', '2026-12-1', '26-12-31', '2026/12/31', '2026-12', '2026-12-31T00:00', ' 2026-12-31', ''];
const RENT = `${HOUSEHOLD}/recurringRules/rent`;
const create = (data, { path = RENT, client = db.owner } = {}) => setDoc(doc(client, path), data);
const update = (data, { client = db.owner } = {}) => updateDoc(doc(client, RENT), data);

describe('recurring rules: read', () => {
  beforeEach(() => db.seed({ [RENT]: recurringRule() }));

  test('allowed: a member', async () => {
    await assertSucceeds(getDoc(doc(db.owner, RENT)));
    await assertSucceeds(getDocs(collection(db.owner, HOUSEHOLD, 'recurringRules')));
  });
  test('denied: another user', async () => {
    await assertFails(getDoc(doc(db.stranger, RENT)));
    await assertFails(getDocs(collection(db.stranger, HOUSEHOLD, 'recurringRules')));
  });
  test('denied: signed out', () => assertFails(getDoc(doc(db.signedOut, RENT))));
});

describe('recurring rules: create', () => {
  test('allowed: without an end', () => assertSucceeds(create(recurringRule())));
  test('allowed: an end after the start', () => assertSucceeds(create(recurringRule({ endDay: '2027-12-31' }))));
  test('allowed: an end on the first day', () => assertSucceeds(create(recurringRule({ endDay: '2026-12-31' }))));
  test('allowed: income, the smallest amount and a note', () =>
    assertSucceeds(create(recurringRule({ kind: 'income', amount: 1, note: 'Salary' }))));
  test('allowed: a field from a newer app', () => assertSucceeds(create(recurringRule({ interval: 2 }))));
  for (const frequency of ['daily', 'weekly', 'monthly', 'yearly']) {
    test(`allowed: ${frequency}`, () => assertSucceeds(create(recurringRule({ frequency }))));
  }

  test('denied: another user', () => assertFails(create(recurringRule({ createdBy: STRANGER }), { client: db.stranger })));
  test('denied: signed out', () => assertFails(create(recurringRule(), { client: db.signedOut })));
  test('denied: a household of someone else', () =>
    assertFails(create(recurringRule(), { path: `${OTHER_HOUSEHOLD}/recurringRules/rent` })));
  test('denied: in the name of someone else', () => assertFails(create(recurringRule({ createdBy: STRANGER }))));
  test('denied: already stopped', () => assertFails(create(recurringRule({ isArchived: true }))));
  test('denied: with a recorded occurrence', () =>
    assertFails(create(recurringRule({ lastOccurrence: '2026-12-31' }))));
  test('denied: null for a missing last occurrence', () => assertFails(create(recurringRule({ lastOccurrence: null }))));

  for (const amount of [0, -1]) {
    test(`denied: an amount of ${amount}`, () => assertFails(create(recurringRule({ amount }))));
  }
  for (const frequency of ['hourly', 'Monthly', '']) {
    test(`denied: the frequency "${frequency}"`, () => assertFails(create(recurringRule({ frequency }))));
  }
  test('denied: an unknown kind', () => assertFails(create(recurringRule({ kind: 'transfer' }))));
  test('denied: an end before the start', () => assertFails(create(recurringRule({ endDay: '2026-12-30' }))));
  for (const day of NOT_DAYS) {
    test(`denied: the start "${day}"`, () => assertFails(create(recurringRule({ startDay: day }))));
    // With the earliest start, so only the shape can be the reason.
    test(`denied: the end "${day}"`, () => assertFails(create(recurringRule({ startDay: '0000-01-01', endDay: day }))));
  }
  for (const field of Object.keys(TYPES)) {
    test(`denied: no ${field}`, () => assertFails(create(without(recurringRule(), field))));
  }
  for (const [title, field, value] of wrongTypes({ ...TYPES, ...DAY_TYPE })) {
    test(`denied: ${title}`, () => assertFails(create(recurringRule({ [field]: value }))));
  }
});

describe('recurring rules: update before the first occurrence', () => {
  beforeEach(() => db.seed({ [RENT]: recurringRule({ endDay: '2027-12-31', future: 1 }) }));

  test('allowed: every field of the form, and a field from a newer app stays', async () => {
    await assertSucceeds(update({
      amount: 1, kind: 'income', walletId: 'bank', categoryId: 'coffee', note: 'x', frequency: 'weekly',
      startDay: '2027-01-01', endDay: '2027-02-01', updatedAt: LATER,
    }));
    assert.equal((await getDoc(doc(db.owner, RENT))).data().future, 1);
  });
  test('allowed: no end any more', () => assertSucceeds(update({ endDay: deleteField(), updatedAt: LATER })));
  test('allowed: stop', () => assertSucceeds(update({ isArchived: true, updatedAt: LATER })));
  test('allowed: the first recorded occurrence', () => assertSucceeds(update({ lastOccurrence: '2026-12-31' })));

  test('denied: another user', () => assertFails(update({ amount: 1 }, { client: db.stranger })));
  test('denied: signed out', () => assertFails(update({ amount: 1 }, { client: db.signedOut })));
  test('denied: another author', () => assertFails(update({ createdBy: STRANGER })));
  test('denied: a creation time that is off by 1µs', () => assertFails(update({ createdAt: CREATED_AT_OFF_BY_1US })));
  test('denied: a start after the end', () => assertFails(update({ startDay: '2028-01-01' })));
  for (const day of [...NOT_DAYS, null, 1]) {
    test(`denied: the last occurrence ${JSON.stringify(day)}`, () => assertFails(update({ lastOccurrence: day })));
  }
  for (const [title, field, value] of wrongTypes({ ...TYPES, ...DAY_TYPE })) {
    test(`denied: ${title}`, () => assertFails(update({ [field]: value })));
  }
});

describe('recurring rules: update after the first occurrence', () => {
  beforeEach(() => db.seed({ [RENT]: recurringRule({ lastOccurrence: '2026-12-31' }) }));

  test('allowed: everything but the days', () =>
    assertSucceeds(update({ amount: 1, walletId: 'bank', categoryId: 'coffee', note: 'x', updatedAt: LATER })));
  test('allowed: another end', () => assertSucceeds(update({ endDay: '2027-06-30' })));
  test('allowed: the next occurrence', () => assertSucceeds(update({ lastOccurrence: '2027-01-31' })));
  test('allowed: writing the same start and frequency again', () =>
    assertSucceeds(update({ startDay: '2026-12-31', frequency: 'monthly' })));

  test('denied: another start', () => assertFails(update({ startDay: '2027-01-01' })));
  test('denied: another frequency', () => assertFails(update({ frequency: 'daily' })));
});

describe('recurring rules: update after it was stopped', () => {
  beforeEach(() => db.seed({ [RENT]: recurringRule({ isArchived: true }) }));

  test('allowed: an edit that another device made before', () => assertSucceeds(update({ note: 'x' })));
  test('allowed: stopping again on another device', () =>
    assertSucceeds(update({ isArchived: true, updatedAt: LATER }, { client: db.ownersOtherDevice })));
  test('denied: starting it again', () => assertFails(update({ isArchived: false })));
});

describe('recurring rules: recording an occurrence', () => {
  beforeEach(() => db.seed({ [RENT]: recurringRule({ frequency: 'daily' }) }));

  const occurrence = (client, day) => doc(client, HOUSEHOLD, 'transactions', `rent_${day}`);
  /** The one batch the apps write for an occurrence. */
  function record(day, { client = db.owner, createdAt = LATER, author } = {}) {
    const batch = writeBatch(client);
    batch.set(occurrence(client, day), transaction({
      amount: 5_000_000, monthKey: day.slice(0, 7), recurringRuleId: 'rent', occurrenceDay: day, createdAt,
      ...(author && { createdBy: author }),
    }));
    batch.update(doc(client, HOUSEHOLD, 'wallets', 'cash'), { transactionsTotal: increment(-5_000_000) });
    batch.update(doc(client, RENT), { lastOccurrence: day });
    return batch.commit();
  }
  const total = async () => (await getDoc(doc(db.owner, HOUSEHOLD, 'wallets', 'cash'))).data().transactionsTotal;
  const last = async () => (await getDoc(doc(db.owner, RENT))).data().lastOccurrence;

  test('allowed: missed days, one batch after the other', async () => {
    for (const day of ['2026-12-31', '2027-01-01', '2027-01-02']) await assertSucceeds(record(day));
    assert.deepEqual([await total(), await last()], [-15_000_000, '2027-01-02']);
  });
  test('denied: the same day from another device, and the balance stays', async () => {
    await assertSucceeds(record('2026-12-31'));
    await assertFails(record('2026-12-31', { client: db.ownersOtherDevice, createdAt: CREATED_AT_OFF_BY_1US }));
    assert.equal(await total(), -5_000_000);
  });
  test('allowed: the days another device has not recorded', async () => {
    await assertSucceeds(record('2026-12-31'));
    await assertFails(record('2026-12-31', { client: db.ownersOtherDevice, createdAt: CREATED_AT_OFF_BY_1US }));
    await assertSucceeds(record('2027-01-01', { client: db.ownersOtherDevice }));
    assert.deepEqual([await total(), await last()], [-10_000_000, '2027-01-01']);
  });
  test('allowed: editing and deleting the transaction', async () => {
    await assertSucceeds(record('2026-12-31'));
    await assertSucceeds(updateDoc(occurrence(db.owner, '2026-12-31'), { note: 'x', updatedAt: LATER }));
    assert.equal((await getDoc(occurrence(db.owner, '2026-12-31'))).data().recurringRuleId, 'rent');
    await assertSucceeds(deleteDoc(occurrence(db.owner, '2026-12-31')));
  });
  test('denied: another user', () => assertFails(record('2026-12-31', { client: db.stranger, author: STRANGER })));
});

test('recurring rules: delete denied, even for a member', async () => {
  await db.seed({ [RENT]: recurringRule() });
  await assertFails(deleteDoc(doc(db.owner, RENT)));
});
