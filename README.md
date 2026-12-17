# Pocket Ledger

A personal finance app for iPhone and iPad. You record each transaction yourself, which keeps you close to where your money goes. It works offline, needs no account, and keeps your data on your device unless you turn on iCloud Sync.

## Accounts

Every account is one of four types, and each type has its own rule.

| Type | For | Rule |
|---|---|---|
| **Debit** | Cash and everyday bank accounts | Money moves in and out freely. |
| **Goal** | Savings with a target | You can't spend from it directly. Move money out with a transfer. |
| **Limit** | Credit cards | Shows how much of the limit you've used. |
| **Debt** | Loans and instalments | Only payments go in, and it never drops below zero. |

## Recording

- Open the **Add** tab, pick Inflow, Outflow or Transfer, then tap the account. The form asks for the amount, a category and any details.
- Details are **Who**, **Place**, **Tags** and a **Note**. Choose which ones the form shows in More → Transaction Details.
- Amount fields work as calculators: `45 / 2` gives 22.50.
- **Templates** sit under their account in the Add tab and can remind you daily, weekly or monthly.

## Insights

- **Where It Went** splits income into spent, saved, debt paid and left over.
- **Pace** and **What Changed** compare this period with your usual one, with one-off purchases left out.
- **Breakdown** groups spending or income by category, account, who, place, tag or bucket. Tap any row to see its transactions.
- Edit Cards hides the cards you don't use.

## Reconciling

Compare an account with your bank. If the two differ, Reconcile adds an adjustment for the gap, and adjustments stay out of your income and spending figures.

## Your data

- Saved on the device with iOS file protection, so it's encrypted while the phone is locked.
- Optional extras: iCloud Sync, automatic backups, a Face ID lock, JSON backups and CSV export.
- Separate books (Personal and Business, say) never mix.

Details are in the [Privacy Policy](Privacy_Policy.md).

## Building

- iOS 17.6 or later, on iPhone and iPad. Written in Swift and SwiftUI; sync uses CloudKit.
- Open `Pocket Ledger.xcodeproj` in Xcode and run the **Pocket Ledger** scheme. The tests run from the same scheme.
- The in-app guide (More → User Guide) explains every feature.

## License

A personal project for learning. Copyright © 2026 Zhi Zheng Yeo.
