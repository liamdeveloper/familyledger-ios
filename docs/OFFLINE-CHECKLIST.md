# Offline checklist

Manual checks that writes work without a connection and sync correctly afterwards.
Run them after any change to repositories, view model writes or Firestore rules.

## How to go offline

- **Simulator (Debug build):** Settings → Debug → turn off **Firestore network**. Firestore then
  reads from its cache and keeps writes on the device, as with no connection. The switch resets
  to on when the app restarts. It does not affect Firebase Auth.
- **Real offline** (Mac Wi-Fi off, or a device in airplane mode): needed for the items marked
  *real offline*, because restarting the app turns the Debug switch back on.

Start from an app that has already launched once online (the first launch needs the network to
create the anonymous account and household).

## Checks

| # | Step | Expected |
|---|---|---|
| 1 | Go offline. Add a wallet with an initial balance. | It appears at once with that balance; the total updates. |
| 2 | Add an expense in that wallet. | The row appears at once under today; month totals and the wallet balance drop by the amount. |
| 3 | Add an income. | Totals and balance rise by the amount. |
| 4 | Edit the expense: change the amount and move it to another wallet. | Both wallets' balances change by the right amounts. |
| 5 | Delete the income, tapping Delete twice quickly. | The row disappears; the balance drops by the amount once. |
| 6 | Add a category and use it in a new transaction. | The category is in the form at once; the transaction shows its icon. |
| 7 | Archive and restore a wallet. | It moves between sections; the total follows. |
| 8 | No alert appeared during steps 1–7. | — |
| 9 | Go back online. | Nothing changes on screen; balances stay the same. |
| 10 | Check the app log (`subsystem == "FamilyLedger"`). | No "failed on the server" or "Skipped a document" messages: the server accepted every queued write. |
| 11 | Check the Firestore console. | Wallet `transactionsTotal` values match the screen; deleted transactions are gone. |
| 12 | *Real offline:* quit and relaunch the app while offline. | The data from before is still shown (from the cache). |
| 13 | *Real offline:* first launch of a fresh install while offline. | "Couldn't Connect" with Try Again; it works once back online. |

## Results

| Date | Build | Steps | Result | Notes |
|---|---|---|---|---|
| 2026-12-17 | Debug, iPhone 17 simulator (iOS 26.3), dev project | 1–5, 7–10 | Pass | Debug switch only. 6, 11–13 not run yet. |
