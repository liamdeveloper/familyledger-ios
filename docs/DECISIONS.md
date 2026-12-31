# Decisions and pitfalls

Why the data and the code are the way they are, and the traps found on the way. The data format itself is in [DATA-CONTRACT.md](DATA-CONTRACT.md).

Status: **Built** is in the app today. **Planned** is decided but not built.

## Decisions

### Share the data contract, not the code

**Built** (iOS side). A later Android app in Jetpack Compose will use the same Firebase project. The two apps share the format of the data, the security rules and the JSON test vectors. Kotlin Multiplatform is not used, because the iOS logic is already written in Swift.

### Specify shared logic with JSON test vectors

**Built** for balances, months, categories, monthly reports, budgets and recurring days. Input and expected output are plain JSON that any language can read, so the vectors describe the logic instead of prose. Vectors for reminders are **planned** together with that feature.

### Store nothing only one platform understands

**Built.** Icons are neutral codes such as `food`, not SF Symbol names, and each app maps them to its own images. Colors are `#RRGGBB`. The same applies to every new field.

### Change balances with increments in the same batch

**Built.** Firestore transactions fail offline, so a transaction and its `FieldValue.increment` on the wallet go in one `WriteBatch`. Nothing waits for the server. The cost is that the rules cannot check that an increment matches its transaction.

### Always use the Gregorian calendar

**Built** (`Calendar.ledger`). `Calendar.current` follows the device settings: with the Buddhist calendar, 2026 would be stored as 2569 and other devices would never find the transaction.

### Test the security rules in the repository

**Built.** The rules protect the data for both apps, so their tests have to be repeatable when Android starts writing. `scripts/test-rules.sh` starts the Firestore emulator and runs [`firebase/tests`](../firebase/tests); every rule has allowed and denied cases. It needs Node 24 or newer, the Firebase CLI (`npm install --global firebase-tools`) and Java 25 (`brew install openjdk@25`), which need not be the default Java. Checked with Node 26.15, firebase-tools 16.0.1 and Java 25.0.5.

The project ID starts with `demo-`, which keeps the Firebase tools away from real projects. The tests do not run in CI yet. Publishing the rules is a separate, manual step.

### Keep string keys stable

**Built** as a convention. Text goes through `Localizable.xcstrings`, and keys stay stable so they can be moved to Android's `strings.xml`.

### Prepare for Android when separating environments

**Planned** (sprint 3). Separate development and production Firebase projects should leave room for an Android app, with its own package name and `google-services.json`.

### Link an email to share data between devices

**Planned** (sprint 3). Anonymous sign-in creates a separate account on every device. An iPhone and an Android phone see the same data only after both use an account linked to an email.

### Store a budget as changes, not one per month

**Built.** A document says "from this month on", and the newest one counts. Setting a budget once is one write, months to come need none, and past months keep their limit. The cost is that an app has to read all budgets, a few dozen documents, and that a change in an earlier month ends where a later one begins.

The document ID is fixed, `{categoryId}_{monthKey}`: two devices that set the same budget offline write the same document, and the later write wins. There is nothing to add up, so nothing can drift.

### Store recurring days as text, not as timestamps

**Built.** Rent is due on the 31st wherever the phone is. A timestamp would be another day in another time zone; `2026-12-31` is not, and the security rules can compare such days as strings. Every occurrence is counted from the start day, so a short month does not move the ones after it.

The rules check only the shape of a day. Checking the length of every month there would be long, and would catch nothing but a mistake of our own apps, which leave such a document out when they read it.

### A recurring rule never starts again

**Built.** Due transactions are recorded as soon as the app opens, however long it was closed. So anything that makes old days due would record them all at once: starting a stopped rule again, moving the last day of one that is over, another frequency after the first occurrence, a start in the past. The app offers none of these; the user stops the rule and creates a new one.

The security rules block the first and the third. They do not know which day it is on the device, so a start in the past and a later end for a rule that is over are only kept out by the app.

An edit writes only the fields the user changed. So a note changed offline neither undoes the amount from another device nor starts a stopped rule again. The kind and the category are one field here: apart, two devices could turn an expense into an income of the category "Food".

Known limit: phone A, offline, changes the amount and sets the last day to 28 February; phone B moves the start to 15 March. The server rejects everything A wrote, because the end would be before the start, and the app does not say so. Look at this again before a household can be shared.

### Record what is due from what the rule says now

**Built.** The app records missed days by itself, without asking, and a missed day gets the amount, wallet and category the rule has when it is recorded. The app does not know what the rule said on that day, and keeping every version of a rule is not worth it: on one phone the days are recorded before the user can reach the form.

- Stopping a rule drops the days that are not recorded yet, for example when another device stops it.
- There is no limit to how many days are caught up. A clock that is set years ahead records years of transactions.
- Budget notifications look at the current month only, so days of an earlier month cause none.
- A day that the server rejects is not tried again until the next launch. Otherwise a rule that can never be recorded, for example because its wallet is gone, would be written and rejected without end.

### Prevent duplicate recurring transactions

**Built, except for the full third layer** (T21). Two devices, or one that was offline, must not record the same occurrence twice. There are three layers:

1. The device only records days after the rule's last recorded one, read from the cache, and remembers what it has recorded since the launch. One run has no pause in it, so two cannot overlap.
2. The transaction ID is fixed: `{ruleId}_{yyyy-MM-dd}`. Two devices write the same document, not two. One wrong character breaks this.
3. The security rules reject a batch for a day that the server has already passed. This layer decides: without it, a second accepted batch would change the balance again even though the document is the same. Today the rules only notice a transaction that still exists, by its `createdAt`. An old device could still record a day again whose transaction was deleted, so do not release this without T21.

A device that was offline may show the balance jump and then return when its batch is rejected.

## Pitfalls

### Timestamps change by up to 1µs

**Handled.** A Firestore `Timestamp` loses up to 1µs on its way through Swift's `Date`. The rules reject an update that changes `createdAt`, so writing back the value that was read can fail the whole batch. Edits therefore never contain `createdAt`. Do not compare times from two devices for equality.

### The first listener can be denied

**Handled.** On the first launch a listener can reach the server before the batch that creates the household. The rules answer `permission-denied`, and Firestore never restarts a denied listener. The app waits for its pending writes and subscribes once more (`liveDocuments`, `resubscribingStream`). Android needs the same.

### Deleting a transaction twice breaks the balance

**Handled.** By default, deleting a document that is already gone succeeds, so the increment in the same batch would be applied again. On one device the app deletes only what is still in its list. For two offline devices the rules decide: a delete is allowed only when the document exists (`resource != null`), so the second batch is rejected as a whole, with its increment. That device can show the balance jump and then return when the server answers.

Two offline devices *editing* the same transaction also make the balance wrong, because both compute the change from the same old version. No fix is planned. This is accepted while a household has one user.

### A write can be sent twice

**Not fixed.** When the app is killed or loses the network after the server stored a batch but before the answer arrived, the Firestore SDK sends the batch again later. The transaction has a fixed ID and stays one document, but the increment is applied a second time, so the wallet is wrong for good. This holds for every batch with an increment, typed or recurring, and was found while testing T20: with the app killed 100 ms after it went online, the server had one transaction of 1 and a wallet changed by 2.

Only the rules can stop it, because the SDK resends by itself. A repeated batch changes nothing in the transaction, so an update with `request.resource.data == resource.data` can be denied, and the increment goes with it. Real edits always change `updatedAt`. On the emulator this rejects a repeated creation and a repeated edit; a repeated delete is already rejected. It is part of T21, with the other rules. A repeated creation of a recurring rule needs a look there too: it writes the whole document and takes `lastOccurrence` away again.

### Editing in another time zone can move a transaction

**Handled.** `monthKey` depends on the device's time zone. If every edit wrote it, correcting a note while abroad could move a transaction to another month. It is written only when the date changes.

The day headers in the list still use the current time zone, so near midnight they can show a day outside the selected month. **Not fixed.**
