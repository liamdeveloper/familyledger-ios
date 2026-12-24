# FamilyLedger

Family finance tracker (Money Lover–style) built as a portfolio project. SwiftUI, iOS 18+, Swift 6, Firebase.

- Requirements and decisions: `docs/SPEC.md` (Vietnamese)
- Current plan: `docs/PLAN-week2.md` (Vietnamese); week 1 is in `docs/PLAN-week1.md`

## Working with the user

- Chat in Vietnamese. Code, comments, commit messages, README and docs meant for recruiters in English.
- A "week" in the plans is a sprint of 5 or 7 working days (Monday to Friday) counted from its start date, not a calendar week.
- One task = one screen or feature, with its logic, storage, UI and tests together, so it can be tried and reviewed on its own.
- Work in small tasks (see the plan). Before a task: state what you will change. After: report build/test results.
- Claude commits and pushes on the task branch and opens the pull request into `develop` (see Branches). **Only the user merges.** Never push to `main`, and push to `develop` directly only when the user asks.
- After finishing a task, update the progress line in the current plan (`docs/PLAN-week*.md`) so a new session can pick up from there.
- Do not add features, dependencies or files beyond the task without asking.
- End every task report with a **review map** (see `docs/REVIEW-CHECKLIST.md`): files grouped by risk (high/medium/low) with what to check in each; what was verified (build, tests, simulator, console) and what was not; assumptions about SDK behavior that were not confirmed; any change not mentioned elsewhere in the report.

## Branches

- `main` is the stable branch, `develop` the working branch. Never work on a task directly on either.
- Every new task starts on its own branch from an up-to-date `develop`: `feature/T14-monthly-report` (`fix/...` for a bug fix, `docs/...` for documents only).
- A pull request into `develop` (`gh pr create --base develop`; GitHub's default base is `main`) is opened only when the task is finished: code done, every test case run on the three task devices, results recorded. It is merged after the user's review and a green CI.
- Use "Squash and merge" for task pull requests, so one task is one commit on `develop` and can be undone with one revert. Merge `develop` into `main` with a normal merge commit.
- Do not start a task that needs another one before that one is merged into `develop`.
- An unfinished task that went wrong is dropped by leaving its branch; a merged one is undone with a revert pull request. Never reset or force-push `develop` or `main`.
- Git does not undo published Firestore rules or stored data. When going back past a rules change, publish the rules from `develop` again.

## Structure

```
project.yml                     XcodeGen spec → FamilyLedger.xcodeproj (generated, not committed)
App/                            thin app target: @main, composition root, Info.plist, assets
Packages/FamilyLedgerKit/
  Sources/LedgerCore/           models, Money, repository protocols, in-memory fakes. No Firebase.
  Sources/LedgerData/           Firestore/Auth implementations of LedgerCore protocols
  Sources/LedgerFeatures/       SwiftUI views + view models. Depends on LedgerCore only.
  Tests/LedgerCoreTests, Tests/LedgerFeaturesTests
firebase/                       firestore.rules, indexes, firebase.json
  tests/                        tests of the rules (Node, Firestore emulator)
```

## Commands

```bash
scripts/test.sh                                     # what CI runs: generate project + test on newest iPhone simulator
scripts/test-rules.sh                               # test firebase/firestore.rules on the emulator; not in CI
xcodegen generate                                   # after editing project.yml or adding App/ files
xcodebuild -scheme FamilyLedger -destination 'platform=iOS Simulator,name=iPhone 17' build
xcodebuild -scheme FamilyLedger -destination 'platform=iOS Simulator,name=iPhone 17' test
```

If the simulator name is missing, pick one from `xcrun simctl list devices available`.

CI (`.github/workflows/ci.yml`) runs `scripts/test.sh` on `macos-26-intel` (Apple silicon runners are often unavailable) with the newest stable Xcode on the runner. Keep CI logic in the script so it can be reproduced locally.

## Rules

- **Money is `Int64` minor units** (VND: 1 = 1đ). Never `Double`/`Float` for amounts. Format only in the UI layer.
- **All user data lives under `households/{householdId}/...`**, even with one member.
- **Firestore data is shared by iOS and a later Android app.** Store nothing only one platform understands (SF Symbol names, locale-formatted dates). Leave a missing value out, never write `null`. Write only the fields that change, so fields added by the other app survive. Once the app has real users, never rename a field or change its type or meaning; only add. IDs are case-sensitive strings.
- A task that changes stored data updates `docs/DATA-CONTRACT.md` (from T12 on) and the JSON test vectors in the same commit, and its report says how Android reads and writes that data. Details: section 4b of `docs/PLAN-week2.md`.
- **Writes must work offline:** never `await` server confirmation before updating UI; no Firestore transactions. Balance changes go in the same `WriteBatch` as the transaction, using `FieldValue.increment`.
- Module names carry the `Ledger` prefix (a module named `Data` would clash with `Foundation.Data`).
- Package strings use `bundle: .module` and the package's `Localizable.xcstrings`.
- Balance delta logic is a pure function in `LedgerCore` and must be unit-tested.
- Delete wallets/categories by archiving (`isArchived`), not hard delete.
- Firebase is imported only in `LedgerData` and `App`. `LedgerFeatures` never imports Firebase.
- View models: `@MainActor @Observable final class`, dependencies via `init`. Repositories are `Sendable` protocols.
- Swift 6 strict concurrency, no warnings left behind. `@preconcurrency import` allowed only for Firebase in `LedgerData`.
- Tests use Swift Testing (`import Testing`). Feature tests use in-memory fakes, never Firebase.
- Do not call `FirebaseApp.configure()` when running tests. Never commit `GoogleService-Info.plist`.
- No force unwraps or `try!` outside tests and previews.
- User-facing strings go through the String Catalog (`Localizable.xcstrings`).

## Testing every task

Finishing the code does not finish the task. After the code is done:

1. Write the full set of manual test cases for the task in `docs/MANUAL-TESTS.md` (English and Vietnamese): main flow, invalid input, limits, empty and error states, offline, Dark Mode, largest text, and the existing screens it affects.
2. Run every case on the three **task devices**: one per iOS version, two regular screens and one large screen. The large screen moves to another iOS version with every task: iOS 27, then 26, then 18, then 27 again (the turn of each task is in section 3b of the current plan). Run the automated tests on all three iOS versions. The other large screens and iPhone Duo wait for the last task of the sprint, which runs every case on all seven devices:

   | iOS | Regular screen | Large screen |
   |---|---|---|
   | 18 | iPhone 16 | iPhone 16 Pro Max |
   | 26 | iPhone 17 | iPhone 17 Pro Max |
   | 27 | iPhone 17 | iPhone 18 Pro Max |
   | 27 | iPhone Duo: closed, half open, open, and folding in the middle of an action | |

3. Fix what fails and run the failed cases again on the devices of that run.
4. Record the results per device in `docs/MANUAL-TESTS.md`. A case that was not run on a device is written down with the reason, never as Pass. Cases for Duo only are still written with the task and marked as left for the end of the sprint; cases for the large screens only run on the large screen of the task, the other two are left.

Test with newly created data only: start from a fresh install and create the wallets and transactions the cases need. While the app has no real users, write no migration code and no cases for data from earlier builds; old test data is deleted.

Only a task that changes nothing the app uses (documents and test files) can skip the manual cases. A change to the Firestore rules cannot. If time is short, cut tasks, not test cases or the full run at the end of the sprint.

## Definition of done

Builds with no warnings, new logic has tests, automated tests pass on iOS 18, 26 and 27, every manual test case of the task has a result on the three task devices (all seven at the end of the sprint), and the results are in the task report.
