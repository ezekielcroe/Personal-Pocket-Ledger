//
//  LedgerCoreTests.swift
//  Pocket LedgerTests
//
//  Characterisation tests for the money logic everything else builds on:
//  balances, account types, group roll-ups, and reading older data files.
//

import XCTest
@testable import Pocket_Ledger

final class LedgerCoreTests: XCTestCase {

    private func tx(_ type: TransactionType, _ amount: Decimal, account: UUID) -> Transaction {
        Transaction(type: type, accountID: account, categoryID: UUID(), amount: amount)
    }

    // MARK: - Balances

    func testDebitBalanceAddsInflowsAndSubtractsOutflows() {
        let account = Account(name: "Checking", initialAmount: 100)
        let other = UUID()
        let history = [tx(.inflow, 50, account: account.id),
                       tx(.outflow, 30, account: account.id),
                       tx(.outflow, 999, account: other)]
        XCTAssertEqual(FinancialCalculator.balance(for: account, in: history), 120)
    }

    func testCreditBalanceIsTheReverse() {
        // Credit accounts track what is owed: spending raises it, payments lower it.
        let card = Account(name: "Card", initialAmount: 200, isCredit: true, targetAmount: 1000)
        let history = [tx(.outflow, 50, account: card.id),
                       tx(.inflow, 120, account: card.id)]
        XCTAssertEqual(FinancialCalculator.balance(for: card, in: history), 130)
    }

    func testTransferTypeIsIgnoredByBalances() {
        // Transfers are stored as an outflow leg and an inflow leg; a bare
        // .transfer row never moves a balance.
        let account = Account(name: "Checking", initialAmount: 10)
        XCTAssertEqual(FinancialCalculator.balance(for: account, in: [tx(.transfer, 5, account: account.id)]), 10)
    }

    func testDecimalAmountsDoNotDrift() {
        let account = Account(name: "Cash")
        let history = (0..<10).map { _ in tx(.inflow, Decimal(string: "0.1")!, account: account.id) }
        XCTAssertEqual(FinancialCalculator.balance(for: account, in: history), 1)
    }

    func testDebtPaymentsAreCappedAtWhatIsOwed() {
        let loan = Account(name: "Loan", initialAmount: 1000, isCredit: true, targetAmount: 0)
        let payment = tx(.inflow, 400, account: loan.id)
        XCTAssertEqual(FinancialCalculator.maxPayment(into: loan, in: [payment]), 600)
        // Editing the payment gives its own amount back.
        XCTAssertEqual(FinancialCalculator.maxPayment(into: loan, in: [payment], excluding: [payment.id]), 1000)
        // An already-overpaid debt can't take any more.
        let overpaid = [tx(.inflow, 1200, account: loan.id)]
        XCTAssertEqual(FinancialCalculator.maxPayment(into: loan, in: overpaid), 0)
    }

    func testProgressPerAccountType() {
        let goal = Account(name: "Laptop", initialAmount: 0, targetAmount: 2000)
        XCTAssertEqual(goal.progress(balance: 600), 0.3)
        XCTAssertEqual(goal.progress(balance: 2500), 1, "progress stops at full")
        let card = Account(name: "Card", initialAmount: 0, isCredit: true, targetAmount: 2000)
        XCTAssertEqual(card.progress(balance: 500), 0.25)
        // Debts fill as they're paid down from the starting balance.
        let loan = Account(name: "Loan", initialAmount: 15000, isCredit: true, targetAmount: 0)
        XCTAssertEqual(loan.progress(balance: 10000)!, 1.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(loan.progress(balance: -50), 1)
        XCTAssertNil(Account(name: "Cash", initialAmount: 10).progress(balance: 10))
    }

    func testMilestones() {
        XCTAssertEqual(Account(name: "Cash").milestone(balance: -1), .overdrawn)
        XCTAssertNil(Account(name: "Cash").milestone(balance: 0))
        let goal = Account(name: "Laptop", initialAmount: 0, targetAmount: 2000)
        XCTAssertEqual(goal.milestone(balance: 2000), .goalReached)
        XCTAssertNil(goal.milestone(balance: 1999))
        let card = Account(name: "Card", initialAmount: 0, isCredit: true, targetAmount: 2000)
        XCTAssertEqual(card.milestone(balance: 2150), .overLimit(by: 150))
        XCTAssertNil(card.milestone(balance: 2000))
        let loan = Account(name: "Loan", initialAmount: 15000, isCredit: true, targetAmount: 0)
        XCTAssertEqual(loan.milestone(balance: 0), .paidOff)
        XCTAssertNil(loan.milestone(balance: 1))
    }

    func testOnlyDebtAccountsHaveAPaymentCap() {
        let card = Account(name: "Card", initialAmount: 0, isCredit: true, targetAmount: 2000)
        let checking = Account(name: "Checking", initialAmount: 100)
        XCTAssertNil(FinancialCalculator.maxPayment(into: card, in: []))
        XCTAssertNil(FinancialCalculator.maxPayment(into: checking, in: []))
    }

    @MainActor
    func testStoreBalanceUsesCacheForStoredAccountAndComputesForEdits() {
        let store = AccountStore()
        store.addAccount(name: "Checking", initialAmount: 100)
        var account = store.accounts[0]
        let history = [tx(.inflow, 25, account: account.id)]
        store.recomputeBalances(using: history)
        XCTAssertEqual(store.balance(for: account, transactions: history), 125)

        account.initialAmount = 0 // an unsaved edit
        XCTAssertEqual(store.balance(for: account, transactions: history), 25)
    }

    func testMonthlyAveragesSpreadOverTheActiveMonths() {
        let account = Account(name: "Cash")
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let history = [Transaction(type: .outflow, accountID: account.id, categoryID: UUID(), amount: 30, date: start),
                       Transaction(type: .outflow, accountID: account.id, categoryID: UUID(), amount: 30,
                                   date: start.addingTimeInterval(59 * 86_400))]
        let stats = FinancialCalculator.stats(for: account, in: history)
        XCTAssertEqual(stats.totalOutflow, 60)
        XCTAssertEqual(stats.monthlyOutflow, 30, "60 days is two months")
        XCTAssertEqual(FinancialCalculator.stats(for: account, in: [history[0]]).monthlyOutflow, 30,
                       "Less than a month counts as one")
    }

    // MARK: - Account Types

    func testAccountTypeFromCreditFlagAndTarget() {
        XCTAssertEqual(Account(name: "a").accountType, .debit)
        XCTAssertEqual(Account(name: "b", targetAmount: 500).accountType, .goal)
        XCTAssertEqual(Account(name: "c", isCredit: true, targetAmount: 500).accountType, .limit)
        XCTAssertEqual(Account(name: "d", isCredit: true).accountType, .debt)
        XCTAssertEqual(Account(name: "e", isCredit: true, targetAmount: 0).accountType, .debt)
        XCTAssertEqual(Account(name: "f", targetAmount: 0).accountType, .debit)
        XCTAssertEqual(Account(name: "g", targetAmount: -5).accountType, .debit)
    }

    @MainActor
    func testConversionsRemoveTheTargetButKeepTheBalance() {
        let store = AccountStore()
        store.addAccount(name: "Trip", initialAmount: 500, targetAmount: 500,
                         targetDate: Date().addingTimeInterval(86_400 * 90), paymentFrequency: .monthly)
        store.addAccount(name: "Card", initialAmount: 2500, isCredit: true, targetAmount: 2000,
                         targetDate: Date().addingTimeInterval(86_400 * 90), paymentFrequency: .monthly)
        let trip = store.accounts[0].id, card = store.accounts[1].id

        store.convertLimitToDebt(trip) // wrong type: ignored
        XCTAssertEqual(store.accounts[0].accountType, .goal)

        store.convertGoalToDebit(trip)
        XCTAssertEqual(store.accounts[0].accountType, .debit)
        XCTAssertNil(store.accounts[0].targetDate)
        XCTAssertEqual(store.balance(for: store.accounts[0], transactions: []), 500)

        store.convertLimitToDebt(card)
        XCTAssertEqual(store.accounts[1].accountType, .debt)
        XCTAssertNotNil(store.accounts[1].paymentFrequency, "A debt keeps its payment plan")
        XCTAssertEqual(store.balance(for: store.accounts[1], transactions: []), 2500)
    }

    // MARK: - Plans and Reconciliation

    func testInstallmentPlansForGoalsAndDebts() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let inSixMonths = Calendar.current.date(byAdding: .month, value: 6, to: now)!
        let goal = Account.installmentPlan(type: .goal, balance: 400, target: 1000,
                                           frequency: .monthly, targetDate: inSixMonths, now: now)
        XCTAssertEqual(goal, InstallmentPlan(periods: 6, amountPerPeriod: 100))
        let debt = Account.installmentPlan(type: .debt, balance: 1200, target: 0,
                                           frequency: .monthly, targetDate: inSixMonths, now: now)
        XCTAssertEqual(debt?.amountPerPeriod, 200)
        XCTAssertNil(Account.installmentPlan(type: .limit, balance: 0, target: 500,
                                             frequency: .monthly, targetDate: inSixMonths, now: now))
        XCTAssertNil(Account.installmentPlan(type: .goal, balance: 0, target: 500,
                                             frequency: .monthly, targetDate: now.addingTimeInterval(-1), now: now),
                     "A date in the past has no plan")
    }

    func testReconciliationFreshness() {
        let now = Date()
        var account = Account(name: "Checking")
        XCTAssertEqual(account.reconciliationFreshness(now: now), .overdue, "Never reconciled")
        account.lastReconciledDate = now.addingTimeInterval(-2 * 86_400)
        XCTAssertEqual(account.reconciliationFreshness(now: now), .fresh)
        account.lastReconciledDate = now.addingTimeInterval(-10 * 86_400)
        XCTAssertEqual(account.reconciliationFreshness(now: now), .stale)
        account.lastReconciledDate = now.addingTimeInterval(-40 * 86_400)
        XCTAssertEqual(account.reconciliationFreshness(now: now), .overdue)
    }

    func testFlowsCountTheFiscalMonthOnly() {
        let month = DateInterval(start: Date(timeIntervalSince1970: 0), duration: 30 * 86_400)
        let id = UUID()
        let history = [Transaction(type: .inflow, accountID: id, categoryID: UUID(), amount: 5, date: month.start),
                       Transaction(type: .outflow, accountID: id, categoryID: UUID(), amount: 2, date: month.start.addingTimeInterval(60)),
                       Transaction(type: .outflow, accountID: id, categoryID: UUID(), amount: 9, date: month.end)]
        let flows = FinancialCalculator.flows(of: history, in: month)
        XCTAssertEqual(flows.inflow, 5)
        XCTAssertEqual(flows.outflow, 2, "The interval's end belongs to the next month")
    }

    // MARK: - Groups

    func testGroupBalanceCountsEachAccountOnceAndSubtractsCredit() {
        let cash = Account(name: "Cash", initialAmount: 1000)
        let card = Account(name: "Card", initialAmount: 300, isCredit: true, targetAmount: 2000)
        let inner = AccountGroup(name: "Inner", memberIDs: [cash.id])
        // Cash appears directly and through the inner group: still counted once.
        let outer = AccountGroup(name: "Outer", memberIDs: [cash.id, card.id, inner.id])

        let total = FinancialCalculator.groupBalance(outer, in: [inner, outer], accounts: [cash, card], transactions: [])
        XCTAssertEqual(total, 700)
        XCTAssertEqual(outer.depth(in: [inner, outer]), 1)
        XCTAssertEqual(inner.depth(in: [inner, outer]), 0)
    }

    func testCycleDetectionWhenAddingMembers() {
        let a = AccountGroup(name: "A")
        var b = AccountGroup(name: "B", memberIDs: [a.id])
        let groups = [a, b]
        XCTAssertTrue(a.wouldCreateCycle(byAdding: b.id, in: groups), "B already contains A")
        XCTAssertTrue(a.wouldCreateCycle(byAdding: a.id, in: groups))
        b.memberIDs = []
        XCTAssertFalse(a.wouldCreateCycle(byAdding: b.id, in: [a, b]))
    }

    func testGroupRollUpStopsAtACycleInStoredData() {
        // Cycles can't be created in the editor, but merged edits from two
        // devices could produce one. The roll-up must still terminate.
        let cash = Account(name: "Cash", initialAmount: 5)
        let aID = UUID(), bID = UUID()
        let a = AccountGroup(id: aID, name: "A", memberIDs: [bID, cash.id])
        let b = AccountGroup(id: bID, name: "B", memberIDs: [aID])
        XCTAssertEqual(a.allAccountIDs(in: [a, b], accounts: [cash]), [cash.id])
    }

    func testLoopsInStoredGroupsDoNotRecurseForever() {
        let aID = UUID(), bID = UUID()
        let a = AccountGroup(id: aID, name: "A", memberIDs: [bID])
        let b = AccountGroup(id: bID, name: "B", memberIDs: [aID])
        let c = AccountGroup(name: "C")
        // Previously each of these recursed until the stack overflowed.
        XCTAssertEqual(a.depth(in: [a, b]), 1)
        XCTAssertFalse(c.wouldCreateCycle(byAdding: a.id, in: [a, b, c]))
        XCTAssertTrue(a.wouldCreateCycle(byAdding: b.id, in: [a, b]))
    }

    func testTopLevelGroupsAreThoseNobodyContains() {
        let cash = Account(name: "Cash")
        let inner = AccountGroup(name: "Joint", memberIDs: [cash.id])
        let outer = AccountGroup(name: "Household", memberIDs: [inner.id])
        let groups = [inner, outer]
        XCTAssertTrue(outer.isTopLevel(in: groups))
        XCTAssertFalse(inner.isTopLevel(in: groups))
    }

    @MainActor
    func testDeletingAGroupRemovesItFromParentGroups() {
        let store = AccountStore() // no book open, so nothing is written to disk
        store.addAccountGroup(name: "Inner", memberIDs: [])
        let inner = store.accountGroups[0]
        store.addAccountGroup(name: "Outer", memberIDs: [inner.id])
        store.deleteAccountGroup(inner)
        XCTAssertEqual(store.accountGroups.map(\.name), ["Outer"])
        XCTAssertTrue(store.accountGroups[0].memberIDs.isEmpty)
    }

    @MainActor
    func testNewAccountJoinsChosenGroupsAndTotalsUpdate() {
        let store = AccountStore()
        store.addAccountGroup(name: "Savings", memberIDs: [])
        let group = store.accountGroups[0]
        store.addAccount(name: "Rainy Day", initialAmount: 250, groupIDs: [group.id])
        XCTAssertEqual(store.accountGroups[0].memberIDs, [store.accounts[0].id])
        XCTAssertEqual(store.groupBalances[group.id], 250, "Cached group total refreshes immediately")
    }

    // MARK: - Names

    @MainActor
    func testNamesAreTrimmedWhenSaved() {
        let accounts = AccountStore(), transactions = TransactionStore()
        accounts.addAccount(name: "  Cash \n", initialAmount: 0)
        accounts.addAccountGroup(name: " Everyday", memberIDs: [])
        transactions.addCategory(name: "Pets  ", type: .outflow, emoji: " 🐶 ")
        transactions.addTemplate(name: "\tRent", type: .outflow)
        XCTAssertEqual(accounts.accounts[0].name, "Cash")
        XCTAssertEqual(accounts.accountGroups[0].name, "Everyday")
        XCTAssertEqual(transactions.categories[0].name, "Pets")
        XCTAssertEqual(transactions.categories[0].emoji, "🐶")
        XCTAssertEqual(transactions.templates[0].name, "Rent")
    }

    // MARK: - Erase

    @MainActor
    func testErasingABookEmptiesItAndRestoresStarterCategories() {
        let accounts = AccountStore(), transactions = TransactionStore() // no book open: nothing is written
        accounts.transactionStore = transactions
        transactions.accountStore = accounts
        accounts.addAccount(name: "Checking", initialAmount: 10)
        accounts.addAccountGroup(name: "Everyday", memberIDs: [accounts.accounts[0].id])
        transactions.addCategory(name: "Pets", type: .outflow, emoji: "🐶")
        transactions.addTemplate(name: "Rent", type: .outflow)
        transactions.addTransaction(type: .outflow, accountID: accounts.accounts[0].id,
                                    categoryID: transactions.categories[0].id, amount: 3, date: Date())
        transactions.savePreset(InsightPreset(name: "View", excludedAccountIDs: [], excludedCategoryIDs: []))

        accounts.resetActiveBook(transactionStore: transactions)

        XCTAssertTrue(accounts.accounts.isEmpty && accounts.accountGroups.isEmpty)
        XCTAssertTrue(transactions.transactions.isEmpty && transactions.templates.isEmpty)
        XCTAssertTrue(transactions.insightPresets.isEmpty && transactions.remarkBuckets.isEmpty)
        XCTAssertEqual(transactions.categories.map(\.name), Category.starterSet.map(\.name))
        XCTAssertTrue(accounts.balances.isEmpty)
    }

    // MARK: - Recovery

    func testDamagedBookListIsRebuiltFromBookFiles() {
        let a = UUID(), b = UUID()
        let names = ["book_index.json.unreadable-20261128-101010",
                     "accounts_\(a.uuidString).json", "transactions_\(a.uuidString).json",
                     "transactions_\(b.uuidString).json",
                     "cloud_sync_state.plist", "accounts_not-a-uuid.json"]
        let index = BookFiles.recoveredIndex(fromFileNames: names)
        XCTAssertEqual(Set(index.books.map(\.id)), [a, b])
        XCTAssertEqual(index.books.count, 2, "Each book appears once even with two files")
        XCTAssertNotNil(index.lastActiveBookID)
        XCTAssertTrue(BookFiles.recoveredIndex(fromFileNames: ["notes.txt"]).books.isEmpty)
    }

    // MARK: - Older Data Files

    func testTransactionFromBeforeRemarksExistedStillLoads() throws {
        let json = """
        {"id":"\(UUID().uuidString)","type":"outflow","accountID":"\(UUID().uuidString)",
         "categoryID":"\(UUID().uuidString)","amount":12.5,"date":"2026-01-02T03:04:05Z",
         "tagIDs":["\(UUID().uuidString)"]}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let transaction = try decoder.decode(Transaction.self, from: Data(json.utf8))
        XCTAssertEqual(transaction.remark, "")
        XCTAssertFalse(transaction.isOutlier)
        XCTAssertEqual(transaction.legacyTagIDs.count, 1)

        let reencoded = String(decoding: try JSONEncoder().encode(transaction), as: UTF8.self)
        XCTAssertFalse(reencoded.contains("tagIDs"), "Legacy tag IDs are never written back")
    }

    func testLegacyTagsFoldIntoRemarks() {
        let tag = LegacyTag(id: UUID(), name: "work")
        var transactions = [Transaction(type: .outflow, accountID: UUID(), categoryID: UUID(), amount: 1, remark: "Lunch")]
        transactions[0].legacyTagIDs = [tag.id]
        var templates: [TransactionTemplate] = []

        XCTAssertTrue(LegacyTagMigration.fold([tag], transactions: &transactions, templates: &templates))
        XCTAssertEqual(transactions[0].remark, "Lunch (work)")
        XCTAssertTrue(transactions[0].legacyTagIDs.isEmpty)
        XCTAssertFalse(LegacyTagMigration.fold([tag], transactions: &transactions, templates: &templates),
                       "Runs once")
    }
}
