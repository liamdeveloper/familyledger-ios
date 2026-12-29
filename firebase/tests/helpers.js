import { readFileSync } from 'node:fs';
import { basename } from 'node:path';
import { after, before, beforeEach } from 'node:test';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, setDoc, setLogLevel, Timestamp } from 'firebase/firestore';

// A rejected write is an expected result here, not something to print.
setLogLevel('silent');

// Test files run at the same time, so each has its own project: they never see each other's data.
export const PROJECT_ID = `demo-family-ledger-${basename(process.argv[1], '.test.js')}`;
export const OWNER = 'alice';
export const STRANGER = 'bob';

/** The household of `OWNER`. `STRANGER` has their own, `OTHER_HOUSEHOLD`. */
export const HOUSEHOLD = 'households/alice-home';
export const OTHER_HOUSEHOLD = 'households/bob-home';

// With microseconds, like a real `createdAt`: Firestore keeps them, Swift's `Date` can lose one.
export const CREATED_AT = new Timestamp(1_798_000_000, 123_456_000);
export const LATER = new Timestamp(1_798_000_600, 0);
export const CREATED_AT_OFF_BY_1US = new Timestamp(CREATED_AT.seconds, CREATED_AT.nanoseconds - 1000);

// Valid documents, as docs/DATA-CONTRACT.md describes them. Tests override single fields.

export const household = (uid, fields = {}) => ({
  name: 'My Household',
  ownerId: uid,
  memberIds: [uid],
  currencyCode: 'VND',
  createdAt: CREATED_AT,
  ...fields,
});

export const wallet = (fields = {}) => ({
  name: 'Cash',
  icon: 'cash',
  initialBalance: 1_000_000,
  transactionsTotal: 0,
  isArchived: false,
  createdAt: CREATED_AT,
  ...fields,
});

/** A top-level category: no `parentId` field. */
export const category = (fields = {}) => ({
  name: 'Food & Drink',
  kind: 'expense',
  icon: 'food',
  colorHex: '#FF9500',
  isDefault: true,
  isArchived: false,
  ...fields,
});

export const transaction = (fields = {}) => ({
  amount: 50_000,
  kind: 'expense',
  walletId: 'cash',
  categoryId: 'food',
  date: CREATED_AT,
  monthKey: '2026-12',
  note: '',
  createdBy: OWNER,
  createdAt: CREATED_AT,
  updatedAt: CREATED_AT,
  ...fields,
});

/** Its document ID has to be `food_2026-12`. */
export const budget = (fields = {}) => ({
  categoryId: 'food',
  monthKey: '2026-12',
  limit: 2_000_000,
  isRemoved: false,
  updatedAt: CREATED_AT,
  ...fields,
});

/** A rule that has recorded nothing yet and has no end: no `lastOccurrence` and no `endDay`. */
export const recurringRule = (fields = {}) => ({
  amount: 5_000_000,
  kind: 'expense',
  walletId: 'cash',
  categoryId: 'food',
  note: '',
  frequency: 'monthly',
  startDay: '2026-12-31',
  isArchived: false,
  createdBy: OWNER,
  createdAt: CREATED_AT,
  updatedAt: CREATED_AT,
  ...fields,
});

/** A copy without one field: `undefined` cannot be written to Firestore. */
export function without(data, field) {
  const { [field]: _, ...rest } = data;
  return rest;
}

/**
 * For every field of `types`, the values the rules must reject: `null`, and a wrong type.
 * Yields `[description, field, value]`.
 */
export function* wrongTypes(types) {
  for (const [field, type] of Object.entries(types)) {
    yield [`${field}: null`, field, null];
    yield type === 'string'
      ? [`${field}: a number`, field, 1]
      : [`${field}: a string`, field, '1'];
    if (type === 'integer') yield [`${field}: a fraction`, field, 1.5];
  }
}

/**
 * Connects this test file to the emulator and gives every test a fresh database holding both
 * households. The returned object has one client per kind of user.
 *
 * `emulators:exec` sets FIRESTORE_EMULATOR_HOST. Without it, creating the environment fails, so
 * the tests cannot run against a real project.
 */
export function useEmulator() {
  const db = {};
  let environment;

  before(async () => {
    environment = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
    });
  });

  beforeEach(async () => {
    await environment.clearFirestore();
    db.owner = environment.authenticatedContext(OWNER).firestore();
    db.ownersOtherDevice = environment.authenticatedContext(OWNER).firestore();
    db.stranger = environment.authenticatedContext(STRANGER).firestore();
    db.newUser = environment.authenticatedContext('carol').firestore();
    db.signedOut = environment.unauthenticatedContext().firestore();
    // Writes documents a test starts from, without checking the rules.
    db.seed = (documents) =>
      environment.withSecurityRulesDisabled(async (admin) => {
        for (const [path, data] of Object.entries(documents)) {
          await setDoc(doc(admin.firestore(), path), data);
        }
      });

    await db.seed({
      [HOUSEHOLD]: household(OWNER),
      [`users/${OWNER}`]: { householdId: 'alice-home', createdAt: CREATED_AT },
      [`${HOUSEHOLD}/wallets/cash`]: wallet(),
      [`${HOUSEHOLD}/wallets/bank`]: wallet({ name: 'Bank', icon: 'bank' }),
      [`${HOUSEHOLD}/categories/food`]: category(),
      [`${HOUSEHOLD}/categories/coffee`]: category({ name: 'Coffee', parentId: 'food' }),
      [OTHER_HOUSEHOLD]: household(STRANGER),
      [`users/${STRANGER}`]: { householdId: 'bob-home', createdAt: CREATED_AT },
    });
  });

  after(() => environment?.cleanup());

  return db;
}
