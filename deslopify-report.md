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

**Branch:** `deslopify/2026-11-28`. It branches from `final` after this session's feature work was committed there as `61943a9`. Each cleanup and fix is its own commit (41 commits). Nothing has been pushed or merged.

**Second round (after your answers):** all eight questions are decided and built, the UX recommendations are done, and the remaining cleanup is done. See *Your decisions*, *UX/UI recommendations* and *Remaining cleanup* below.

**Third round (17 December, text only):** the Manifesto and every Help guide were rewritten to be shorter, and each claim was checked against the app. The Help folder went from 1,083 lines to 766. Branch: `deslopify/2026-12-17-help-copy`, from `fix/duo-unfolded-portrait`.

**Fourth round (17 December, Insights only):** a review of the rebuilt Insights tab, after you tried it on your phone. Branch: `deslopify/2026-12-17-insights`, from `5f3f594` (the rebuild). Your points and what changed are under *Insights review* below.

## How to run and verify

- Open `Pocket Ledger.xcodeproj` in Xcode 27 and run the `Pocket Ledger` scheme.
- Tests: `xcodebuild test -project "Pocket Ledger.xcodeproj" -scheme "Pocket Ledger" -destination "platform=iOS Simulator,name=iPhone Duo"`. Any iOS 27.2 simulator works; the test target requires 27.2.
- **Result now:** the build has zero warnings and all 90 tests pass (57 existed at the start of this pass).
- **Manually checked in the iPhone Duo simulator:**
  - launch with the original data intact;
  - Accounts, Reconcile and the More split view;
  - a deliberately damaged book file is set aside and the user is told (the simulator's data was restored afterwards);
  - second round: the Transactions split view (empty state and detail column placeholder) and the shared search field in the account picker, with the Duo open.
- **Not checked by hand:** the transaction detail column with real transactions in it, the new delete dialogs, the Erase alert, the app-lock cover, and reminders firing on the last day of short months (the scheduling maths is unit-tested).

## Insights review

Your feedback, and what was done about each point. Decisions you made at the start: story order, paired columns for income and spending, a sentence plus a bar for What Changed, and commits on this branch.

| Your point | What changed |
|---|---|
| 1. Charts are cramped; "Typical" collides with bars | Reference lines no longer carry text inside the plot. Their name and figure sit in a key under the chart (`ChartKey`): Pace shows "so far" and "Typical by now"; item detail shows "Typical" and "Same month last year". Every chart leaves headroom above its tallest mark (`chartDomain`). |
| 2. Tapping a month shouldn't navigate | A tap selects a period and dims the others; tapping it again clears it. The "Show <month>" button and the view model's jump-to-period code are gone. The waterfall still opens a flow's detail screen, because you didn't raise that one. |
| 3. Spending/Income toggle only affected one chart | The page-wide toggle is gone. The trend is now **Income and Spending**: paired columns per period, with the tapped period's In, Out and Left written under it. The breakdown keeps its own switch in its title ("Spending ⌃ by Category ⌃"), since it's the only card that needs one. |
| 4. What Changed dots were hard to read | Each row now says it in words, "$294.70 so far · usually $87.97 by now", with a bar and a marker labelled "usual", and a line naming the cause ("Bigger purchases: $36.84 each, usually about $16.77" or "More visits: 14, usually about 9"). New items say "the first time in your recent history". The cause comes from `MoversRanker.driver`, which compares the change in visit count with the change in average spend per visit and names the larger. |
| 5. Waterfall, rates and pace useful | Kept as they were, apart from the Pace key. |
| 6. Spending by Day only on wide screens; choose cards | The calendar is on phones too, as an ordinary month grid that stretches to the card. Its shades now scale to the 90th percentile of spending days, so one rent-sized day no longer leaves every other day on the palest shade; the legend says "$360.26 or more". **Edit Cards** (filter menu, or the button at the end of the page) has a switch per card. The order stays fixed. |
| 7. Flow felt scattered | One order on every width: Where It Went → Pace → What Changed → Income and Spending → Spending by Day → Breakdown → Bills. Wide screens put this period (the first three) beside its history (trend, calendar). The only page-wide controls left are the period and filters. |

Also removed: the per-flow "typical" figures the old trend picker used (`trendTypical`), the strip chart, and the headline sentence builder that What Changed's rows replace. Help › Insights describes the new cards and Edit Cards.

Checked in the iPhone 18 Pro simulator with seeded data: every card on a month, tapping a trend month and clearing it, the calendar shades, the breakdown title, and hiding and showing a card. Not checked by hand: wide-screen layout after the reorder, Week view, and the all-cards-hidden message.

## Changes made

Behaviour-preserving changes:

| Commit | What and why |
|--------|--------------|
| `5b6f0fa` | Characterisation tests for balances, account types, group totals and reading older data files. |
| `a302ce6` | Removed about 350 lines of dead code, including the never-shown `CategoryDetailView`, an unused group API, unused formatters and an unused timestamp-ID generator. |
| `d7e743f` | Replaced changelog-style "FIX/NEW/CHANGED" comments and references to the old `BudgetApp` name with comments that describe the code. Corrected a comment that misdescribed group "depth" (it's the height below a group). Removed meaningless `public` modifiers, and applied the theme once instead of twice. |
| `38811db` | Collapsed four copies of the "accounts of type X, A to Z" list into one helper. |
| `bb8059f` | Detail and edit screens now read the cached balance instead of recalculating it from every transaction about 10 times per render. |
| `98b940f` | One copy each of the instalment maths, days since reconciled, the current fiscal month and money in/out per period (each existed two or three times). Shared formatters instead of new ones on every redraw. `AccountStats` trimmed to what's shown. Sheets no longer re-inject environment objects. |
| `1bde81c` | The Transactions tab's grouping is now `TransactionGrouper`, a pure, tested type. One `SearchField` and one `FloatingAddButton` replace three search bars and two add buttons. |
| `54a0e9b` | `HelpView` split into one file per guide (`UI/Features/Settings/Help`). |
| `9150ed1` | `InsightsView` split by card; its bar, row and saved-view sheets have their own files. |
| `f22c27e` | `AccountDetailView` split into status, progress and activity files. Account conversions moved into `AccountStore`. |
| `a42b4d9` | Saving a transfer moved from the form into `TransactionStore.addTransfer`/`updateTransfer`. |
| `6495a19` | `AddTransactionView` split into rows, suggestions, rules and saving files. |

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
| `4a0ac60` | A non-credit account with a target of 0 or less is Debit, not Debt (Q8). |
| `ad388f4` | The app locks only when it goes to the background (Q4). A plain cover hides balances while the app is inactive, so the app switcher stays private. |
| `21328e0` | ⌘A adds an account only on the Accounts tab; elsewhere it's Select All again (Q7). |
| `c83cab0` | Every new book starts with the default categories, which now live in one list, `Category.starterSet` (Q5). |
| `1e05575` | Erase Current Book wipes the whole book and resets categories to the defaults, cancels its reminders, says exactly what goes, and offers Back Up First (Q1). |
| `235bdf9` | System categories are hidden from Manage Categories and can't be edited. A category's type can still change; editing a transaction whose category no longer matches asks for a new one (Q2). |
| `3dd2c9d` | Limit accounts are labelled as all-time ("Limit Used", "Limit"), not monthly (Q3). |
| `851b378` | Monthly reminders on the 29th–31st also fire on the last day of shorter months (Q6). |
| `6afb332` | Insights uses today's date each time it recalculates, and updates when categories, groups or the fiscal start day change. |
| Third round | Manifesto: "Offline First" replaced with "Your Data, Your Call" (export or opt-in, encrypted iCloud sync; no Pocket Ledger servers) and a new "Mindful, Not Automatic" principle. Every Help guide shortened. Getting Started and Account Types use the same type icons as the Accounts list (new `AccountTypeGuideRow`). Removed the `FlowLayout` the old Taxonomy chips used. Guide titles made plain: "The Four Pillars" is Account Types, "Taxonomy" is Categories & Remarks, "Interface Ergonomics" is Interface. |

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
| Medium | Erase Current Book deleted accounts and groups as well as transactions, but kept templates whose reminders kept firing for deleted accounts. | `AccountStore.resetActiveBook` | **Fixed** (Q1) |
| Low | Insights' "current period" is fixed when the screen first loads, so it goes stale if the app stays open past midnight or month end. It also doesn't recalculate when categories, groups or the fiscal start day change elsewhere. | `InsightsView` | **Fixed** |
| Low | A monthly reminder set for the 29th–31st doesn't fire in shorter months. | `NotificationManager` | **Fixed** (Q6) |
| Low | Template, category and account names aren't trimmed, and a template can be saved with an empty name. | Several forms | **Fixed**: trimmed in the stores; template names required. |
| Low | ⌘A overrode Select All in text fields. | `PocketLedgerApp` | **Fixed** (Q7) |
| Low | The Manifesto said data never leaves the device and there are no servers, but iCloud sync exists (opt-in, encrypted). | `ManifestoView` | **Fixed** |
| Low | Guides sent people to "Settings → Categories", "Settings → Remark Buckets" and "Open Settings"; the tab is called More, and books are under My Books. | Getting Started, Taxonomy, Power User | **Fixed** |
| Low | The Goal guide described a "Maturity badge" and converting to Debit; the app shows Goal Reached and Unlock as a Debit Account. | Account Types guide | **Fixed** |
| Low | The swipe guide listed Edit and Archive for transactions; transactions swipe right to Duplicate and left to Delete. Accounts, templates and categories swipe right to Edit. | Interface guide | **Fixed** |
| Low | The multi-select guide pointed to a "select button"; it's labelled Edit. The Reconciliation guide said plugs are added "automatically"; they're added when you tap Plug the Gap. | Interface, Reconciliation guides | **Fixed** |
| Low | Getting Started used a target icon for Goal and a yellow warning icon for Debt, unlike the rest of the app. "setitng" typo. | Getting Started | **Fixed** |

Checked and found **not** to be bugs:
- Edit Account's number formatter keeps two decimal places.
- Converting between Goal/Debit and Limit/Debt keeps the credit setting, so balances stay correct.
- The fiscal start day is always 1–28.

## Your decisions

All eight questions are answered and built.

1. **Erase Current Book** wipes the whole book. Categories go back to the defaults, the book's reminders are cancelled, and the alert lists what goes and offers Back Up First. With iCloud Sync on, it also says the book is erased on other devices.
2. **System categories** are hidden from Manage Categories and can't be edited through the store. Type changes aren't blocked. A transaction whose category no longer matches its type keeps the category until it's edited; then the category is cleared and a valid one must be picked. The Edit Category screen explains this when the type changes.
3. **Limit accounts** show all-time figures. Labels now say "Limit Used", "Limit" and "Used", and say the balance doesn't reset.
4. **App lock** happens only on going to the background. While the app is merely inactive (Control Center, a notification, the Face ID prompt), a plain cover hides balances without asking for Face ID. This keeps balances out of the app switcher, which the old behaviour also did.
5. **Default categories** go into every new book. They're defined once, in `Category.starterSet` (`Domain/Models/Category.swift`), ready for you to rework. Existing books aren't changed.
6. **Monthly reminders** on the 29th–31st fire on the last day of shorter months. One-off reminders are scheduled 12 months ahead and topped up whenever the book opens.
7. **⌘A** adds an account only while the Accounts tab is open.
8. **Non-credit account with a target of 0 or less** is Debit.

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
- Second round:
  - `LedgerCoreTests`: erase, name trimming, account conversions, instalment plans, reconciliation freshness, fiscal-month flows, monthly averages, Debit for a zero target;
  - `ReminderTests` (new): last-day-of-month reminders;
  - `TransactionListTests`: section grouping, search, net flow, transfers created and edited as a pair;
  - `SyncRecordsTests`: a book with categories of the user's own isn't an "unused starter book".
- From this session's feature work: `SyncRecordsTests`, `ExportTests`.
- Insights rebuild: `InsightsModulesTests` and `TransactionDetailsTests`. Fourth round added two: which cause What Changed names (visits or purchase size), and that hidden cards are stored in page order and ignore names a later version might add.
- Existing: `MathParserTests`, `InsightsEngineTests`, `RemarkMatcherTests`, `EntrySuggestionsTests`.

Not covered by automated tests: the SwiftUI screens themselves, and live CloudKit sync, which needs the iCloud container set up first.

## Remaining cleanup

Everything listed in the first round is done:

| Area | Done |
|------|------|
| Oversized views | `AddTransactionView`, `AccountDetailView`, `InsightsView` and `HelpView` are split; transfer saving and account conversions moved into the stores; `TransactionGrouper` is pure and tested. The largest file is now `AccountStore` (about 730 lines). |
| Duplicated UI logic | Balance and type colours, type names, days since reconciled, the fiscal period, instalment maths, search bars and add buttons each exist once. |
| Formatters | Cached in `Formatters`. |
| Sheets | No longer re-inject environment objects. |
| `AccountStats` | Only the shown figures remain. |

Still open, by choice:
- The view splits use extensions, so members those files share are `internal` rather than `private`. Pulling each card into its own small view with explicit inputs would tighten that, but it's a larger change.
- `ReconcileView` (about 600 lines) and `FilterSheet` (about 500) weren't on the list and are left as they are.

## UX/UI recommendations

All agreed and done.

1. **Confirm destructive swipes** (`e6453d8`). Categories, groups, archived accounts, templates and bulk-deleted transactions now ask first, naming the item and what depends on it. A category in use offers Archive Instead. A single transaction swipe still deletes at once, as in Mail.
2. **Protect system categories** (`235bdf9`).
3. **Honest Limit labels** (`3dd2c9d`).
4. **Form fixes** (`e20eb1c`). Names are trimmed and template names are required.
5. **Insights empty state** (`15df163`).
6. **One look per account type** (`b374d47`). Every screen takes names, icons and colours from `Account+UI.swift`.
7. **Help copy** (`59ead21`).
8. **Wide-screen polish** (`e240ff7`). Transactions shows the tapped transaction beside the list, with From/To for transfers and Edit, Duplicate and Delete. Templates keep a readable width and show when each reminder fires.
