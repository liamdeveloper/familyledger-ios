# FamilyLedger

Family finance tracker (Money Lover–style) built as a portfolio project. SwiftUI, iOS 18+, Swift 6, Firebase.

- Requirements and decisions: `docs/SPEC.md` (Vietnamese)
- Current plan: `docs/PLAN-week1.md` (Vietnamese)

## Working with the user

- Chat in Vietnamese. Code, comments, commit messages, README and docs meant for recruiters in English.
- Work in small tasks (see the plan). Before a task: state what you will change. After: report build/test results.
- **Do not commit.** The user reviews and commits. Prepare a suggested commit message.
- After finishing a task, update the progress line in the current plan (`docs/PLAN-week*.md`) so a new session can pick up from there.
- Do not add features, dependencies or files beyond the task without asking.
- End every task report with a **review map** (see `docs/REVIEW-CHECKLIST.md`): files grouped by risk (high/medium/low) with what to check in each; what was verified (build, tests, simulator, console) and what was not; assumptions about SDK behavior that were not confirmed; any change not mentioned elsewhere in the report.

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
```

## Commands

```bash
scripts/test.sh                                     # what CI runs: generate project + test on newest iPhone simulator
xcodegen generate                                   # after editing project.yml or adding App/ files
xcodebuild -scheme FamilyLedger -destination 'platform=iOS Simulator,name=iPhone 17' build
xcodebuild -scheme FamilyLedger -destination 'platform=iOS Simulator,name=iPhone 17' test
```

If the simulator name is missing, pick one from `xcrun simctl list devices available`.

CI (`.github/workflows/ci.yml`) runs `scripts/test.sh` on `macos-26-intel` (Apple silicon runners are often unavailable) with the newest stable Xcode on the runner. Keep CI logic in the script so it can be reproduced locally.

## Rules

- **Money is `Int64` minor units** (VND: 1 = 1đ). Never `Double`/`Float` for amounts. Format only in the UI layer.
- **All user data lives under `households/{householdId}/...`**, even with one member.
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

## Definition of done

Builds with no warnings, tests pass, the feature works on the simulator, and new logic has tests.
