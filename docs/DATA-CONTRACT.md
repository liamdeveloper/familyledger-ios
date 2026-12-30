# Data contract

The Firestore data shared by the iOS app and a later Android app. Both apps read and write the same documents, so this file, not the Swift code, says what the data means.

It describes what is **stored today**. A task that changes stored data updates this file and the [test vectors](#test-vectors) in the same commit. The reasons behind the choices are in [DECISIONS.md](DECISIONS.md).

Words used below: **rules** are the security rules in [`firebase/firestore.rules`](../firebase/firestore.rules), checked by the server for every app. **App** marks what only the app code guarantees: the server accepts data that breaks it, so each app has to do it right.

## Paths

| Path | One document per |
|---|---|
| `users/{uid}` | Signed-in user; `uid` is the Firebase Auth user ID |
| `households/{householdId}` | Household |
| `households/{householdId}/wallets/{walletId}` | Wallet |
| `households/{householdId}/categories/{categoryId}` | Category |
| `households/{householdId}/transactions/{transactionId}` | Transaction |
| `households/{householdId}/budgets/{categoryId}_{monthKey}` | Change of a category's budget |
| `households/{householdId}/recurringRules/{ruleId}` | Recurring transaction |

All user data lives under a household, even with one member. `users/{uid}` only says which household to open.

## IDs

- IDs are opaque strings, compared exactly and **case-sensitive**. Never change the case of an ID, and never assume a format when reading one.
- New households, wallets, categories, transactions and recurring rules get a random UUID made on the device, so creating works offline. iOS writes it in upper case (`UUID().uuidString`).
- **Budgets have a fixed ID** instead: the category ID as it is, an underscore, and the month, for example `7B0C1F52-3C1D-4E0B-9C5A-0D6E1F2A3B4C_2026-12`. Two devices that set the same budget write the same document. Rules: the ID must fit the fields `categoryId` and `monthKey`.
- **A transaction recorded for a recurring rule has a fixed ID** too: `{ruleId}_{yyyy-MM-dd}`, for example `9D1E6A40-1B7C-4C55-8E0B-2F6A7C3D5E11_2026-12-31`. The rule ID is copied as it is, in the same case: one different character would let two devices record the same day twice.
- The ID is only the document name. It is not repeated as a field; a budget and a recorded transaction store its two parts.

## Types

| Type here | Firestore type | Notes |
|---|---|---|
| string | string | |
| boolean | boolean | |
| money | integer (64-bit) | Smallest unit of the currency; VND: 1 = 1đ. Never a floating-point number |
| timestamp | timestamp | A moment in time, without a time zone |
| month | string | `yyyy-MM`, see [monthKey](#monthkey) |
| day | string | `yyyy-MM-dd`, see [Days](#days) |
| kind | string | `income` or `expense` |
| frequency | string | `daily`, `weekly`, `monthly` or `yearly` |
| icon | string | See [Icon codes](#icon-codes) |
| color | string | `#RRGGBB`. App: the rules accept any string, and iOS shows gray for an invalid one |

**Money limits.** The apps accept at most 15 digits: 999,999,999,999,999, also as a negative initial balance. App: the rules accept any 64-bit integer. Sums on iOS stop at the 64-bit limits instead of overflowing.

## Fields

Every field is required unless marked optional. In the "Written" column:

- **create**: written once, when the document is created. Never write it again.
- **edit**: written at creation and by edits.
- **increment**: only changed with `FieldValue.increment`.

### `users/{uid}`

| Field | Type | Written | Meaning |
|---|---|---|---|
| `householdId` | string | create | The user's household. Rules: the user must be a member of it |
| `createdAt` | timestamp | create | App: not checked by the rules |

### `households/{householdId}`

| Field | Type | Written | Meaning |
|---|---|---|---|
| `name` | string | create | |
| `ownerId` | string | create | `uid` of the creator. Rules: cannot change |
| `memberIds` | array of string | create | Exactly `[ownerId]` for now. Rules: cannot change |
| `currencyCode` | string | create | `VND`, the only currency for now |
| `createdAt` | timestamp | create | Rules: cannot change |

The rules allow a member to change `name` and `currencyCode`, but no app does so yet.

### `wallets/{walletId}`

| Field | Type | Written | Meaning |
|---|---|---|---|
| `name` | string | edit | App: trimmed, not empty |
| `icon` | icon | edit | |
| `initialBalance` | money | edit | Entered by the user, may be negative |
| `transactionsTotal` | money | increment | Sum of the wallet's transactions, income minus expense. Rules: must be `0` at creation |
| `isArchived` | boolean | edit | Hidden from pickers and from the total balance |
| `createdAt` | timestamp | create | Wallets are listed in this order. Rules: cannot change |

The balance is `initialBalance + transactionsTotal`. It is computed, not stored. Wallets have no color field: each app picks one from the icon.

### `categories/{categoryId}`

| Field | Type | Written | Meaning |
|---|---|---|---|
| `name` | string | edit | App: trimmed, not empty |
| `kind` | kind | edit | App: never changes after creation, although an edit writes the same value again. The rules do not check that |
| `icon` | icon | edit | |
| `colorHex` | color | edit | |
| `isDefault` | boolean | edit | Created with the household. App: never changes, like `kind` |
| `isArchived` | boolean | edit | Hidden from pickers |
| `parentId` | string, **optional** | edit | Rules: a string if present, never `null`. See [Category levels](#category-levels) |

### `transactions/{transactionId}`

| Field | Type | Written | Meaning |
|---|---|---|---|
| `amount` | money | edit | Rules: always greater than 0; `kind` gives the direction |
| `kind` | kind | edit | App: the same as the category's kind |
| `walletId` | string | edit | App: an existing wallet |
| `categoryId` | string | edit | App: an existing category. A child category stores the child's ID only |
| `date` | timestamp | edit | When the money was spent or received, chosen by the user |
| `monthKey` | month | with `date` | See [monthKey](#monthkey) |
| `note` | string | edit | `""` when there is none: the field is required |
| `recurringRuleId` | string, **optional** | create | The recurring rule it was recorded for. Missing on a transaction the user added |
| `occurrenceDay` | day, **optional** | create | The day of that rule. Stays when the user gives the transaction another `date`. App: there exactly when `recurringRuleId` is; iOS treats a transaction with only one of them as one the user added |
| `createdBy` | string | create | `uid` of the author; for a recurring rule, of the user whose device recorded it. Rules: must be the signed-in user, cannot change |
| `createdAt` | timestamp | create | Rules: cannot change |
| `updatedAt` | timestamp | edit | Device time of the last write |

### `budgets/{categoryId}_{monthKey}`

Every write contains all of these fields, see [Writing](#writing).

| Field | Type | Written | Meaning |
|---|---|---|---|
| `categoryId` | string | every write | App: an existing category of the kind `expense`, at the top level or a child. Rules: part of the ID, so it cannot change |
| `monthKey` | month | every write | The first month the budget applies to, chosen by the user. Rules: part of the ID, so it cannot change |
| `limit` | money | every write | What may be spent per month. Rules: always greater than 0, also when removed |
| `isRemoved` | boolean | every write | `true`: no budget from this month on. `limit` then keeps the limit that ended |
| `updatedAt` | timestamp | every write | Device time of the last write |

What the documents mean together is in [Budget limits](#budget-limits).

### `recurringRules/{ruleId}`

A transaction that repeats, such as rent. The apps record it on every day it is due, see [Recording what is due](#recording-what-is-due).

| Field | Type | Written | Meaning |
|---|---|---|---|
| `amount` | money | edit | Rules: always greater than 0; `kind` gives the direction |
| `kind` | kind | edit | App: the same as the category's kind |
| `walletId` | string | edit | App: an existing wallet. A hidden one stays in use |
| `categoryId` | string | edit | App: an existing category. A hidden one stays in use |
| `note` | string | edit | `""` when there is none: the field is required |
| `frequency` | frequency | edit, until the first occurrence is recorded | Every 1 day, week, month or year |
| `startDay` | day | edit, until the first occurrence is recorded | The first occurrence. App: today or later when it is chosen |
| `endDay` | day, **optional** | edit | The last day an occurrence can be on. Rules: not before `startDay` |
| `lastOccurrence` | day, **optional** | only when an occurrence is recorded | The newest recorded occurrence. Rules: missing at creation. App: it only moves forward |
| `isArchived` | boolean | when it is stopped | `true`: stopped. Rules: `false` at creation, and it never goes back to `false` |
| `createdBy` | string | create | `uid` of the author. Rules: must be the signed-in user, cannot change |
| `createdAt` | timestamp | create | Rules: cannot change |
| `updatedAt` | timestamp | edit | Device time of the last edit, or of stopping. Recording an occurrence leaves it alone |

Once `lastOccurrence` is there, the rules reject another `startDay` or `frequency`. App: also once `startDay` is before today, recorded or not. The days they give are in [Recurring days](#recurring-days).

Editing and stopping:

- An edit writes only the fields that the user changed, and `updatedAt`. **`kind` and `categoryId` are written together when either changes**, because a category belongs to one kind: written alone, one could end up next to the other one from a device that was offline, and an expense would be recorded as income. An old `startDay` that is written back would undo another device's, or be rejected together with the whole edit.
- Removing the last day deletes `endDay`. A new one is today or later.
- Stopping writes `isArchived` = `true` and `updatedAt`, nothing else.
- Look at the newest stored version before writing: a rule that is over is not edited any more.

## Reading

- Ignore fields you do not know: a newer app may have added them.
- iOS leaves out a document with a missing required field, a wrong type, an unknown `kind` or `frequency`, or a day that does not exist, and logs it. The rest of the list still shows. A skipped transaction is missing from the month's totals but still counts in the wallet balance.
- `monthKey` of a transaction is only used in queries. A transaction without it never appears.
- Budgets: read the whole collection. The budget of a month can be years old, so do not filter by month.
- Recurring rules: read the whole collection, stopped ones included.
- Transactions of a month: `monthKey == "2026-12"`, ordered by `date` descending. This needs the index in [`firebase/firestore.indexes.json`](../firebase/firestore.indexes.json). Equal dates are then sorted on the device by `createdAt` descending, then by ID descending.
- A listener opened right after creating the household can be denied once; see [DECISIONS.md](DECISIONS.md#the-first-listener-can-be-denied).

## Writing

1. **One `WriteBatch` per user action**, and never a Firestore transaction, which fails offline. Apply it locally and do not wait for the server before updating the screen. If the server rejects the batch, Firestore undoes all of it.
2. **Leave a missing value out. Never write `null`.** The rules reject `null` in every field they check, also in the optional `parentId`, `endDay` and `lastOccurrence`, and with it the whole batch. They do not check `recurringRuleId` and `occurrenceDay`: leave those out as well.
3. **Create with `set`, edit with `update`.** An `update` keeps the fields a newer app added, and it cannot bring a deleted document back. Never `set` an existing document. **Budgets are the exception:** always `set` with merge, with every field. The device may not know that another one has created the document already; merge works in both cases and also keeps the fields a newer app added.
4. **An edit writes only editable fields.** Never `create` fields, `transactionsTotal` or `lastOccurrence`. An edit of a recurring rule leaves out `isArchived` too: an old copy would try to start a stopped rule again. In particular, do not write back a `createdAt` that was read: it can differ by 1µs, and the rules reject that.
5. **Remove an optional field** with `FieldValue.delete()`. Leaving it out of an `update` keeps the old value.
6. Wallets, categories, budgets, recurring rules, households and users are never deleted (rules). Wallets and categories are hidden with `isArchived`, recurring rules are stopped with it, budgets end with `isRemoved`. Transactions are deleted, and only while they exist: the rules reject deleting one that is already gone, and with it the whole batch.

What iOS does today: an edit writes **all** editable fields of the document, changed or not. There are two exceptions: `monthKey`, and recurring rules, where only the changed fields are written. When two devices edit different fields of one document while offline, the later write therefore also restores the older value of the other field. Writing only the changed fields is allowed and is better.

### Wallet balances

Creating, editing or deleting a transaction also changes `transactionsTotal` in the affected wallets, **in the same batch**, with `FieldValue.increment`.

| Action | Batch |
|---|---|
| Create | `set` the transaction, increment its wallet by the signed amount |
| Edit | `update` the transaction, undo the old signed amount and add the new one; two wallets if it moved |
| Delete | `delete` the transaction, increment its wallet by minus the signed amount. If another device deleted it first, the rules reject the batch, so the wallet is not changed twice |

The signed amount is `+amount` for income and `-amount` for expense. A wallet whose change is zero is not written. The exact results are in [`balance-delta.json`](../Packages/FamilyLedgerKit/Tests/LedgerCoreTests/Vectors/balance-delta.json).

The rules cannot check that an increment matches its transaction. Use the stored version of the transaction as "old", not a copy taken when a form was opened, and make sure that a second tap cannot save or delete twice.

### Recording what is due

Each app records the transactions of recurring rules by itself: when the rules arrive or change, when it comes back to the foreground, and when a new day begins while it is open. It works offline.

- Go through every rule that is not stopped, **also one whose `endDay` has passed**: a day before it may still be missing. The days are those of the [schedule](#recurring-days) after `lastOccurrence`, or from `startDay` on if there is none, up to today. Record them oldest first.
- One day is **one batch**: `set` the transaction with its fixed ID, increment its wallet as for any new transaction, and `update` the rule with `lastOccurrence` = that day, nothing else.
- The transaction has the amount, kind, wallet, category and note that the rule has at that moment, also for a day that was missed. `date` is 12:00 noon of the day in the time zone of the device, and `monthKey` follows from it. Hidden wallets and categories stay in use.
- Afterwards it is an ordinary transaction. Editing it never writes `recurringRuleId` or `occurrenceDay`. After deleting it, it is not recorded again, because `lastOccurrence` has passed its day.
- App: keep in memory which day was recorded last for each rule. An older version of the rule can still arrive, and comes back when the server rejects a batch; recording the day again each time would never end.
- If two devices record the same day, the rules reject the second batch as a change of `createdAt`, and the wallet is not changed twice. *Planned (T21):* the rules also reject a day that is not after the stored `lastOccurrence`. Until then only the app prevents that.

The exact results are in [`recurring-transactions.json`](../Packages/FamilyLedgerKit/Tests/LedgerCoreTests/Vectors/recurring-transactions.json).

### A new household

The first launch writes everything in one batch: the household, `users/{uid}`, the default wallet and the default categories. All apps create the same set, listed in [`household-defaults.json`](../Packages/FamilyLedgerKit/Tests/LedgerCoreTests/Vectors/household-defaults.json). IDs are new for each household. Names are stored in the app's language at that moment (only English for now) and are ordinary data afterwards.

Create a household only when the server confirms that `users/{uid}` does not exist. An answer from the local cache is not enough: it could give the user a second household.

## monthKey

The month of `date`, as `yyyy-MM`, for example `2026-12`.

- Always the Gregorian calendar and the digits 0–9, whatever the device settings are.
- The time zone is the one of the device at the moment of writing.
- An edit writes `monthKey` **only if `date` changed**; a new time on the same day counts as a change. Otherwise correcting a note in another time zone could move the transaction to another month.
- Rules: must match `[0-9]{4}-(0[1-9]|1[0-2])`. App: the rules do not check that it fits `date`.

The exact results are in [`month-key.json`](../Packages/FamilyLedgerKit/Tests/LedgerCoreTests/Vectors/month-key.json).

## Days

A calendar day as `yyyy-MM-dd`, for example `2026-12-21`: what is due on a day, not at a moment. It has no time zone, and days can be compared as strings.

- Always the Gregorian calendar and the digits 0–9, whatever the device settings are. "Today" is the day in the time zone of the device.
- Rules: only the shape is checked, `[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])`. App: never write a day that does not exist, such as `2027-02-30`. A document with one is left out when reading.

The exact results are in [`day-key.json`](../Packages/FamilyLedgerKit/Tests/LedgerCoreTests/Vectors/day-key.json).

## Category levels

Categories have at most two levels. A child has the ID of its parent in `parentId`. A top-level category has no `parentId` field.

A stored `parentId` counts only if all of these are true:

1. the parent exists;
2. it has the same `kind`;
3. it has no `parentId` itself, not even an invalid one.

Otherwise the category is treated as top-level, so bad data, for example from two offline devices, never makes a category disappear. The stored value is left as it is until the user saves the category's form.

Rules: `parentId` must be a string if it is present, so `null` is rejected. To move a child to the top level, remove the field with `FieldValue.delete()`. App: the rules check none of the three conditions above.

Hiding a parent also hides its children, without changing the children's own `isArchived`. Showing it again brings back the children that were visible before.

The exact results are in [`category-tree.json`](../Packages/FamilyLedgerKit/Tests/LedgerCoreTests/Vectors/category-tree.json).

## Monthly report

Nothing is stored for reports. Each app reads the transactions of a `monthKey` and all categories, and adds them up itself:

- A transaction counts as income or expense by its **own** `kind`, not by that of its category. Transactions of hidden wallets and in hidden categories count.
- A parent's total includes its children, by the [category levels](#category-levels) of today: moving a category to another parent also changes the reports of past months.
- Transactions whose category does not exist are shown together as one entry.
- Entries are sorted by total, largest first. Equal totals keep the order of the category list. That list is sorted by name on the device, so this order can differ between languages.
- Percentages are whole numbers that add up to exactly 100: round every share down, then give the missing points to the largest remainders. The calculation needs more than 64 bits; do not use floating point.
- A day counts the transactions whose `date` is on it in the time zone of the **device**, in the Gregorian calendar. Every day of the month is shown, also with 0.
- `monthKey` does not follow a change of time zone, so a `date` can be outside its month on this device. It is never left out: a date before the month counts on the first day, a date after it on the last day. So the days of a month always add up to its total.

The exact results are in [`monthly-report.json`](../Packages/FamilyLedgerKit/Tests/LedgerCoreTests/Vectors/monthly-report.json). How a chart combines small entries is up to each app.

## Budget limits

A budget applies from its month on, until the category has a newer one. Changing or removing it in February therefore does not change December and January.

- The limit of a category in a month comes from the budget with the **latest `monthKey` that is that month or earlier**. There is no limit if it has `isRemoved: true`, or if there is no such budget. Month keys can be compared as strings.
- To set or change a limit from a month on, write the budget of that month. To remove it from a month on, write the budget of that month with `isRemoved: true` and the limit that applied until then.
- App: write nothing when the user saves the limit that already applies. A budget of that month would stop it from following a later change of the earlier one.
- A budget of a later month stays as it is: a limit set for December ends where February has its own. Tell the user which months change.
- A parent and its children can each have a limit. They are independent, and an expense in a child counts for both, by the [category levels](#category-levels) of today.
- App: only expense categories have budgets. A hidden category keeps its budget but is not offered for a new one.

The exact results are in [`budget-limits.json`](../Packages/FamilyLedgerKit/Tests/LedgerCoreTests/Vectors/budget-limits.json).

### Budget progress

What was spent of a budget is not stored either. Each app adds it up from the transactions of the `monthKey`, the limits of that month and all categories:

- Spent is the total of the category's **expenses**, by the `kind` of the transaction, with those of its children, exactly as in the [monthly report](#monthly-report). Income never counts.
- The percentage is a whole number, **rounded down**: 79.9% is 79. The calculation needs more than 64 bits; do not use floating point, and do not divide the limit by 100 first.
- From 80 percent a budget is close to its limit, from 100 percent nothing is left. A percentage above 100 is shown as it is.
- The number on the tab counts the budgets of the **current** month at 100 percent or more: a parent and its child are two, and hidden categories count. A limit of a category that does not exist, or that is not an expense category, does not count.

The exact results are in [`budget-progress.json`](../Packages/FamilyLedgerKit/Tests/LedgerCoreTests/Vectors/budget-progress.json).

### Budget notifications

Each device notifies on its own, and nothing about it is stored in Firestore, so two devices can both tell about the same budget. The rule for both apps:

- Tell about a budget of the **current** month that is at 80 or at 100 percent, by the levels above, if this device has not told about that level yet. How it got there does not matter: an expense, a lower limit, or another device.
- Each category is told at most once per level and month, also when the spending goes down and up again, and when the limit changes or is removed and set again. After 100 percent, 80 is not told any more; a jump over both tells only 100.
- What was told is kept on the device, separately for each household. Until the user has answered the question about notifications nothing counts as told; after a refusal it does, so old news does not appear when they allow it later.

## Recurring days

The days a rule is due follow from `startDay`, `frequency` and `endDay` alone:

- `startDay` is the first one. It also gives the day of the week, of the month or of the year.
- Count calendar days, not hours: a day can have 23 or 25 hours where the clocks change.
- **Count every occurrence from `startDay`**, never from the one before. In a month without that day it is the last day of the month: 31 January, 28 February, 31 March. A yearly rule from 29 February is due on 28 February in other years.
- `endDay` is included.
- The next occurrence, as the list shows it, is the first one after `lastOccurrence` that is today or later. A stopped rule has none.
- A rule is over once it is stopped or `endDay` is before today. App: a rule that is over cannot be changed or started again, because everything that was due in between would be recorded. The user creates a new one.

The exact results are in [`recurring-schedule.json`](../Packages/FamilyLedgerKit/Tests/LedgerCoreTests/Vectors/recurring-schedule.json).

## Icon codes

`icon` holds a neutral code, never the name of a platform's image. Each app maps codes to its own images. The list is `IconCode` in [`IconCode.swift`](../Packages/FamilyLedgerKit/Sources/LedgerCore/Models/IconCode.swift):

`food` `coffee` `cart` `bag` `car` `fuel` `bus` `airplane` `house` `electricity` `water` `wifi` `phone` `tv` `game` `movie` `book` `graduation` `medical` `heart` `pet` `running` `clothes` `scissors` `gift` `cash` `card` `chart` `briefcase` `people` `tools` `sofa` `document` `other` `plus` `wallet` `bank` `coin`

- Show a fallback image for an unknown code, and keep the code when saving. The rules accept any string.
- `plus` is used by a default category but is not offered in the icon pickers.

## Changing the data later

- Once the app has real users, only add: never rename a field, or change its type or meaning, and never rename or remove an icon code.
- An app must work when a newer field is missing.
- Add an enum value (such as a new `kind`) only after every app can read it. An older app skips the whole document, which makes its totals wrong.

While the app has no real users, breaking changes are allowed and old test data is deleted.

## Where the two apps could drift apart

> The statements about Kotlin come from general knowledge. They are **unconfirmed until the Android app is written**; check them then.
>
> Parts marked *planned* are about data that is not stored yet.

| Topic | How they could differ | Common rule |
|---|---|---|
| Money | If Kotlin writes a `Double`, the rules reject it | `Long` ↔ `Int64`; at most 15 digits, the same limit in both apps |
| Missing values | Swift leaves the field out, Kotlin tends to write `null`; the rules treat `null` as a wrong type and reject the whole batch, also for the optional `parentId` | No value means **no field**, never `null` (`parentId`, `endDay`, `lastOccurrence`, `recurringRuleId`, `occurrenceDay`) |
| `isArchived`, `isDefault`, `isRemoved` | Firestore on Kotlin names fields after getters, so it may store `archived` | Take field names from this contract and declare them explicitly in Kotlin; do not let them be derived |
| Editing a document | An app that overwrites the whole document deletes fields the other app added | Write only the fields being edited (`update`). A budget write has to create or edit: use `set` with merge |
| `monthKey` and days | Formatting in the device's language can give digits other than 0–9, or a Buddhist year | Gregorian calendar, ASCII digits, fixed format, time zone of the device when writing; `monthKey` is rewritten only when the date changes |
| Moments in time | Swift's `Date` rounds differently from Kotlin's `Timestamp` | Never write `createdAt` again; never compare times from two devices for equality |
| IDs | Swift makes upper-case UUIDs, Kotlin lower-case ones | IDs are verbatim, case-sensitive strings; never change their case, also when joining them into another ID |
| Enums | An old app that meets an unknown value skips the whole document, which makes totals wrong | Add a value only when both apps can read it |
| Icons and colors | SF Symbol names mean nothing on Android | Neutral codes, colors as `#RRGGBB` |
| Default wallets and categories | Each app could create a different set for a new household | One set, in `household-defaults.json`; a Swift test compares `HouseholdDefaults` with it |
| Calculations | Totals of a parent category, order of equal totals, percentages that add up to 100, the budget limit of a month, the percentage spent of it (rounded down), 31 January → 28 February → 31 March | JSON test vectors that both apps run |

## Test vectors

JSON files in [`Packages/FamilyLedgerKit/Tests/LedgerCoreTests/Vectors/`](../Packages/FamilyLedgerKit/Tests/LedgerCoreTests/Vectors/). Swift tests read them now, and the Android tests will read the same files. They are the specification of the shared logic.

| File | Specifies |
|---|---|
| `balance-delta.json` | Wallet increments for creating, editing and deleting a transaction |
| `month-key.json` | `monthKey` of an instant in a time zone, and the months before and after |
| `category-tree.json` | Parents, hidden categories, and the groups shown in lists and pickers |
| `household-defaults.json` | What a new household starts with |
| `monthly-report.json` | Totals of a month, by category, with percentages |
| `budget-limits.json` | The limits of a month, and the ID of a budget document |
| `budget-progress.json` | What was spent of each budget of a month, the percentage and the level, and the number on the tab |
| `day-key.json` | The day of an instant in a time zone, and strings that are not a day |
| `recurring-schedule.json` | The days a recurring rule is due |
| `recurring-transactions.json` | The transactions to record for a rule on a day: ID, day, `date` and `monthKey` |

Format: plain JSON. Amounts are integers and need a 64-bit type. Instants are ISO 8601 in UTC with whole seconds, and time zones are IANA names. A missing value is left out, as in Firestore: `old`, `new`, `parentId`, `keptId`, `endDay`, `lastOccurrence`, `isArchived` (then `false`) and, for a rule that is not due again, `expected` are optional, and in `monthly-report.json` the entry for categories that do not exist has no `id`. The order inside `visibleGroups`, `hiddenGroups`, `expenseEntries`, `incomeEntries` and their `children`, and of the `expected` transactions, matters; the order of `hidden` and of object keys does not.
