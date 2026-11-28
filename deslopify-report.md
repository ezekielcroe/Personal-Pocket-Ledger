# Deslopify report: Pocket Ledger

## Summary

Pocket Ledger is an offline-first personal finance app for iPhone and iPad (SwiftUI, iOS 17.6+). It's built around four account types (Debit, Goal, Limit, Debt) and supports multiple separate books, reconciliation, templates with reminders, and an Insights page. Since this session it also has opt-in iCloud sync, richer exports and backups, and wide-screen layouts.

**Overall state:** better than most AI-iterated projects. The money maths is sound: amounts are stored and calculated as `Decimal`, and floating-point is only used for display. Most of the stores are tidy. The serious problems were:
- what happens when a data file fails to load;
- group nesting logic that had never been hardened against bad data;
- a handful of screens that changed data behind the store's back, so cached totals went stale.

**Most serious issue (Critical, fixed):** a damaged or temporarily unreadable data file was treated as "no data yet" and overwritten on the next save. A damaged book list was replaced with a new, empty "Personal" book.

**Scope and mode:** Clean and fix. That means behaviour-preserving cleanup, tests, and fixes for clear bugs. Anything with unclear intent is under *Questions for you*, and UX ideas are recommendations only.

**Assumed critical flows** (inferred from the README and code, not confirmed): recording transactions and transfers, account and group balances, reconciliation, switching books, backup and restore, and iCloud sync.

**Branch:** `deslopify/2026-11-28`. It branches from `final` after this session's feature work was committed there as `61943a9`. Each cleanup and fix is its own commit (17 commits). Nothing has been pushed or merged.

## How to run and verify

- Open `Pocket Ledger.xcodeproj` in Xcode 27 and run the `Pocket Ledger` scheme.
- Tests: `xcodebuild test -project "Pocket Ledger.xcodeproj" -scheme "Pocket Ledger" -destination "platform=iOS Simulator,name=iPhone Duo"`. Any iOS 27.2 simulator works; the test target requires 27.2.
- **Result now:** the build has zero warnings and all 75 tests pass (57 existed at the start of this pass).
- **Manually checked in the iPhone Duo simulator:**
  - launch with the original data intact;
  - Accounts, Reconcile and the More split view;
  - a deliberately damaged book file is set aside and the user is told (the simulator's data was restored afterwards).

## Changes made

Behaviour-preserving changes:

| Commit | What and why |
|--------|--------------|
| `5b6f0fa` | Characterisation tests for balances, account types, group totals and reading older data files. |
| `a302ce6` | Removed about 350 lines of dead code, including the never-shown `CategoryDetailView`, an unused group API, unused formatters and an unused timestamp-ID generator. |
| `d7e743f` | Replaced changelog-style "FIX/NEW/CHANGED" comments and references to the old `BudgetApp` name with comments that describe the code. Corrected a comment that misdescribed group "depth" (it's the height below a group). Removed meaningless `public` modifiers, and applied the theme once instead of twice. |
| `38811db` | Collapsed four copies of the "accounts of type X, A to Z" list into one helper. |
| `bb8059f` | Detail and edit screens now read the cached balance instead of recalculating it from every transaction about 10 times per render. |

Bug fixes (each commit fixes one bug, unless noted):

| Commit | What changed for the user |
|--------|---------------------------|
| `7900e76` | Damaged or unreadable data files are never overwritten (see the Critical bug below). |
| `7e069a7` | A loop in nested groups can no longer crash the app. |
| `c01136f` | Reconcile lists top-level groups and every account in them. |
| `96f8ac4` | The group total explanation text checks the right accounts. |
| `289610e` | Adding an account to groups updates group totals immediately, and deleting a group removes it from its parent groups. |
| `d0684a9` | Saving a group no longer reshuffles its members. |
| `9c50c60` | Three Transactions-list fixes in one commit: recent transactions no longer go missing, bulk delete refreshes balances (and removes transfer partners), and an older search can't overwrite newer results. |
| `ee3beb1` | Reminders open in the right book and are cancelled when their book is deleted. |
| `9ffaae3` | Two fixes in one commit: the Haptic Feedback setting is honoured everywhere, and the debt "Payoff Goal" shows your currency symbol. |
| `317ea23` | Keyboard shortcut names match the tabs they open, and ⌘4/⌘5 now open Insights and More. |
| `6fb842b` | The default tab is applied once per launch. |
| `e791645` | A failed save now shows an alert instead of only printing to the developer log. |

## Bugs found

| Severity | What happens | Where | Status |
|----------|--------------|-------|--------|
| Critical | If a book file couldn't be decoded (damaged, or written by a newer app version), the book loaded empty and the next save overwrote the real data. If the book list failed to load, including during a locked background launch, a fresh "Personal" book replaced it and every other book vanished from the list. | `AccountStore` and `TransactionStore` loading | **Fixed**: damaged files are renamed aside and kept; a damaged book list is rebuilt from the book files; an unreadable file stops loading and shows Try Again. |
| High | A loop in nested groups (A inside B, B inside A) made group depth and cycle checks recurse until the app crashed. The editor prevents loops, but with iCloud sync two devices could each create half of one. | `AccountGroup.swift` | **Fixed** |
| High | Reconcile chose "top-level" groups by the wrong rule. It listed the innermost groups, hid their parents, and left accounts that sit directly in a parent group off the screen entirely. | `ReconcileView` | **Fixed** |
| Medium | Transactions dated between "3 months ago today" and the start of the oldest month section (today: 28–31 August) appeared in no section. | `TransactionListView` | **Fixed** |
| Medium | Bulk-deleting transactions left account and group balances showing the old totals. | `TransactionListView` | **Fixed** |
| Medium | Tapping a reminder from a book other than the open one did nothing. Deleting a book left its reminders firing. | App delegate, `AccountStore` | **Fixed** |
| Medium | A failed save (for example, a full device) was only printed to the developer log, so edits could be lost silently. | Store write functions | **Fixed** |
| Medium | A new account added to groups during creation didn't refresh the group totals, and was found by name (wrong if two accounts share a name). | `AddAccountView` | **Fixed** |
| Low | Deleting a group left its ID inside parent groups. | `AccountStore.deleteAccountGroup` | **Fixed** |
| Low | Saving a group shuffled its member order, which also made iCloud upload an unchanged group again. | `AddAccountGroupView` | **Fixed** |
| Low | A slow, superseded search could overwrite newer results. | `TransactionListView` | **Fixed** |
| Low | Haptics played even with Haptic Feedback turned off. | Add Transaction, Reconcile, Account detail | **Fixed** |
| Low | Shortcut menu labels didn't match their tabs ("Go to Groups" opened Transactions). | `PocketLedgerApp` | **Fixed** |
| Low | The default tab could bounce you away from Accounts when the main view reappeared. | `ContentView` | **Fixed** |
| Low | The group total explanation text depended only on the first account in the book. | `AccountGroupDetailView` | **Fixed** |
| Low | The debt "Payoff Goal" always showed "$". | `AccountDetailView` | **Fixed** |
| Low | Insights' "current period" is fixed when the screen first loads, so it goes stale if the app stays open past midnight or month end. It also doesn't recalculate when categories, groups or the fiscal start day change elsewhere. | `InsightsViewModel` | Not fixed: low impact, and best handled together with the planned Insights split (see Remaining cleanup). |
| Low | A monthly reminder set for the 29th–31st doesn't fire in shorter months. | `NotificationManager` / `EditTemplateView` | Needs decision (Q6) |
| Low | Template, category and account names aren't trimmed, and a template can be saved with an empty name. | Several forms | Not fixed; offered as part of the UX batch below. |

Checked and found **not** to be bugs:
- Edit Account's number formatter keeps two decimal places.
- Converting between Goal/Debit and Limit/Debt keeps the credit setting, so balances stay correct.
- The fiscal start day is always 1–28.

## Questions for you

1. **"Erase Current Book" deletes more than it says.** The alert says it deletes "all transactions". It also deletes every account and group. It keeps categories, templates (which then point at deleted accounts, and whose reminders keep firing), saved filters and buckets. Which do you intend: delete transactions only, or wipe the whole book clean? I'd make it a full wipe with accurate wording, plus an offer to make a backup first.
2. **System categories can be edited and deleted.** The Transfer and Reconciliation Adjustment categories appear in Manage Categories. They can be renamed or deleted with a swipe and no confirmation, and any category's Inflow/Outflow type can be flipped after it has transactions. Should system categories be hidden or locked, and should a type change be blocked once a category is used?
3. **Limit accounts.** The detail screen labels a Limit account's balance "Spent This Period", and Edit calls it a "monthly limit". The balance actually covers all time and never resets. Is it meant to reset each period? If so, that's a feature to build; if not, the labels should change.
4. **App lock triggers on "inactive".** Pulling down Control Center or the notification shade locks the app, and the Face ID prompt itself can briefly make the app inactive. Is that strict behaviour intended, or should it lock only when the app goes to the background?
5. **New books start with no categories.** Only the very first book gets the defaults (Food, Housing, Lifestyle, Income). Should every new book get them too?
6. **Monthly reminders on the 29th–31st** skip months that don't have that day. Should they fall back to the last day of the month?
7. **⌘A means "Add Account".** On iPad and Mac that overrides Select All in text fields. Do you want to keep it, or move it (for example to ⇧⌘A)?
8. **Non-credit account with a target of 0 or less** is classified as Debt. The app can't create one today, but restored or synced data could contain one. Should it count as Debit instead?

## Tests added

- `LedgerCoreTests` (new):
  - debit and credit balance maths, and Decimal accuracy;
  - account-type rules;
  - group totals with no double counting, and credit subtracted;
  - cycle detection, including loops in stored data;
  - top-level group detection;
  - group delete clean-up;
  - adding an account to groups updates totals;
  - balances read from the cache versus computed for an edited copy;
  - rebuilding the book list from book files;
  - decoding older files and legacy tag migration.
- `TransactionListTests` (new): the archive cutoff matches the month sections, and bulk delete removes transfer partners and refreshes balances.
- From this session's feature work: `SyncRecordsTests`, `ExportTests`.
- Existing: `MathParserTests`, `InsightsEngineTests`, `RemarkMatcherTests`, `EntrySuggestionsTests`.

Not covered by automated tests: the SwiftUI screens themselves, and live CloudKit sync, which needs the iCloud container set up first.

## Remaining cleanup

Work identified but not done. These are large, behaviour-neutral refactors that are better done deliberately than squeezed into this pass.

| Area | Proposal | Effort |
|------|----------|--------|
| Oversized views | Split `AddTransactionView` (about 1,100 lines) into amount field, remark field, category chips, saved banner and a form model. Move the transfer save logic into the store. | Large |
| | `AccountDetailView` (about 1,000 lines): split into conversion, reconciliation status, target progress, installment plan, statistics and archive sections. Move account conversions into the store. | Medium |
| | `InsightsView` (about 1,000 lines): give each card its own file, as well as `AllocationBar`, `BreakdownBarRow` and the preset sheets. | Medium |
| | `HelpView` (about 1,000 lines): one file per guide. | Small |
| | `TransactionListView`: move the grouping into a pure, testable `TransactionGrouper`. | Medium |
| Duplicated UI logic | Balance colour by account type is implemented five times, and type colours disagree (debit is green in one place and neutral in another; "Budget" versus "Limit" in Add Account). Other duplicates: days since reconciled (three copies), fiscal period range (three), installment maths (three), three search bars and two floating add buttons. | Medium |
| Formatters | Date and number formatters are created inline during rendering; cache them. | Small |
| Sheets | Several sheets re-inject environment objects they already inherit. | Small |
| `AccountStats` | Daily, weekly and yearly averages are calculated but never shown. | Small |

## UX/UI recommendations

All open for discussion. Ordered by impact on the critical flows.

1. **Confirm destructive swipes.**
   - **Issue:** swiping deletes categories, account groups and archived accounts immediately, with no confirmation and no undo.
   - **Effect:** one stray swipe deletes a category used by hundreds of transactions; they then show "Unknown".
   - **Suggestion:** a confirmation that names the item, like Delete Book already has.
   - **Effort:** small.
2. **Protect system categories** (depends on question 2).
   - **Issue:** Transfer and Reconciliation Adjustment can be renamed or deleted.
   - **Effect:** transfers and plugs lose their category.
   - **Suggestion:** hide them from Manage Categories, or show them locked.
   - **Effort:** small.
3. **Honest labels on Limit accounts** (depends on question 3).
   - **Issue:** "Spent This Period" and "monthly limit" describe something the app doesn't do.
   - **Effect:** users expect a monthly reset that never comes.
   - **Effort:** small for wording; large for a real reset.
4. **Batch of small form fixes.**
   - **Issue:** names aren't trimmed, and an empty template name can be saved.
   - **Suggestion:** trim names and require a non-empty name.
   - **Effort:** small.
5. **Insights empty state.**
   - **Issue:** with no data, the Trend chart shows bare month labels across an empty plot.
   - **Suggestion:** show the same "No data for this period" message the breakdown card uses.
   - **Effort:** small.
6. **One look per account type.**
   - **Issue:** type colours and names differ between screens.
   - **Suggestion:** use `Account+UI.swift` everywhere.
   - **Effort:** medium; overlaps with Remaining cleanup.
7. **Help copy.**
   - **Issue:** the guide mentions "Shortcuts", but the app has no Shortcuts actions.
   - **Suggestion:** remove the mention, or build the actions.
   - **Effort:** small.
8. **Wide-screen polish** (from the iPhone Duo work).
   - **Issue:** Transactions and Templates are still single stretched lists on wide screens.
   - **Suggestion:** a split view with the transaction detail on the right, like Accounts.
   - **Effort:** medium.

Items 1, 2, 4, 5 and 7 can go together as one small batch once you've answered questions 1–3.
