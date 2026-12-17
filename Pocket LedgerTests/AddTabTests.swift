//
//  AddTabTests.swift
//  Pocket LedgerTests
//
//  The Add tab's rules (EntryChoices) and the Transactions tab's section
//  summaries (GroupSummaryBuilder).
//

import XCTest
@testable import Pocket_Ledger

private typealias Transaction = Pocket_Ledger.Transaction

final class AddTabTests: XCTestCase {

    private let checking = Account(name: "Checking")
    private let card = Account(name: "Card", isCredit: true, targetAmount: 2000)
    private let fund = Account(name: "Fund", targetAmount: 5000)
    private let loan = Account(name: "Loan", isCredit: true)
    private let old = Account(name: "Old", archivedDate: Date(timeIntervalSince1970: 1_700_000_000))
    private var accounts: [Account] { [checking, card, fund, loan, old] }

    // MARK: Entry choices

    func testSourceAccountsFollowTheTypeRules() {
        XCTAssertEqual(EntryChoices.sourceAccounts(for: .inflow, in: accounts).map(\.name),
                       ["Checking", "Card", "Fund", "Loan"], "Any active account takes money in")
        XCTAssertEqual(EntryChoices.sourceAccounts(for: .outflow, in: accounts).map(\.name),
                       ["Checking", "Card"], "No spending straight from a Goal or a Debt")
        XCTAssertEqual(EntryChoices.sourceAccounts(for: .transfer, in: accounts).map(\.name),
                       ["Checking", "Card", "Fund"], "A Goal may be drawn on; a Debt may not")
    }

    func testTemplatesSitUnderTheirAccountAndType() {
        let templates = [
            TransactionTemplate(name: "Rent", type: .outflow, accountID: checking.id),
            TransactionTemplate(name: "coffee", type: .outflow, accountID: checking.id),
            TransactionTemplate(name: "Salary", type: .inflow, accountID: checking.id),
            TransactionTemplate(name: "Lunch", type: .outflow, accountID: card.id),
        ]
        XCTAssertEqual(EntryChoices.templates(templates, type: .outflow, accountID: checking.id).map(\.name),
                       ["coffee", "Rent"], "Sorted by name, ignoring case")
        XCTAssertEqual(EntryChoices.templates(templates, type: .inflow, accountID: card.id), [])
    }

    func testTemplatesWithoutAUsableAccountAreFlagged() {
        let templates = [
            TransactionTemplate(name: "Fine", type: .outflow, accountID: checking.id),
            TransactionTemplate(name: "No account", type: .outflow),
            TransactionTemplate(name: "Archived", type: .inflow, accountID: old.id),
            TransactionTemplate(name: "Spends from a Goal", type: .outflow, accountID: fund.id),
            TransactionTemplate(name: "Deleted account", type: .inflow, accountID: UUID()),
        ]
        XCTAssertEqual(EntryChoices.templatesNeedingAccount(templates, accounts: accounts).map(\.name),
                       ["Archived", "Deleted account", "No account", "Spends from a Goal"])
    }

    // MARK: Section summaries

    private let calendar = Calendar.current
    private let food = UUID(), rent = UUID(), salary = UUID(), plug = UUID(), transferCategory = UUID()

    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    private func tx(_ type: TransactionType, _ amount: Decimal, _ date: Date, category: UUID,
                    account: Account? = nil, oneOff: Bool = false, linked: UUID? = nil, id: UUID? = nil) -> Transaction {
        Transaction(id: id, linkedTransactionID: linked, type: type, accountID: (account ?? checking).id,
                    categoryID: category, amount: amount, date: date, isOutlier: oneOff)
    }

    private func summaries(_ transactions: [Transaction], now: Date) -> [TransactionGrouper.GroupID: GroupSummary] {
        let groups = TransactionGrouper.groups(for: transactions, categories: [], accounts: accounts,
                                               searchText: "", showsArchived: true, now: now, calendar: calendar)
        let types = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0.accountType) })
        return GroupSummaryBuilder.summaries(for: groups, allTransactions: transactions, accountTypes: types,
                                             plugCategoryIDs: [plug], now: now, calendar: calendar)
    }

    func testSummaryLeavesOutTransfersAndPlugsAndRanksSpending() throws {
        let now = date(2026, 12, 17)
        let outLeg = UUID(), inLeg = UUID()
        let transferOut = tx(.outflow, 500, date(2026, 11, 3), category: transferCategory, linked: inLeg, id: outLeg)
        let transferIn = tx(.inflow, 500, date(2026, 11, 3), category: transferCategory, account: fund,
                            linked: outLeg, id: inLeg)
        let transactions = [
            tx(.inflow, 5000, date(2026, 11, 1), category: salary),
            tx(.outflow, 1800, date(2026, 11, 2), category: rent),
            tx(.outflow, 30, date(2026, 11, 5), category: food),
            tx(.outflow, 20, date(2026, 11, 6), category: food),
            tx(.inflow, 40, date(2026, 11, 7), category: plug),
            transferOut, transferIn,
            tx(.outflow, 99, date(2025, 1, 1), category: food), // archived
        ]
        let result = summaries(transactions, now: now)
        let november = try XCTUnwrap(result[TransactionGrouper.Period.lastMonth(calendar.date(byAdding: .month, value: -1, to: now)!).id])
        XCTAssertEqual(november.income, 5000)
        XCTAssertEqual(november.spent, 1850)
        XCTAssertEqual(november.leftOver, 3150)
        XCTAssertEqual(november.count, 4)
        XCTAssertEqual(november.topSpending.map(\.categoryID), [rent, food])
        XCTAssertEqual(november.topSpending.last?.count, 2)
        XCTAssertNil(result[TransactionGrouper.Period.archived.id], "Archived transactions get no summary")
    }

    func testWholeMonthIsComparedWithItsUsualOneOffsLeftOut() throws {
        let now = date(2026, 12, 17)
        var transactions = (5...10).map { month in tx(.outflow, 100, date(2026, month, 15), category: food) }
        transactions.append(tx(.outflow, 300, date(2026, 11, 10), category: food))
        transactions.append(tx(.outflow, 1000, date(2026, 11, 11), category: food, oneOff: true))
        let result = summaries(transactions, now: now)

        let november = try XCTUnwrap(result[TransactionGrouper.Period.lastMonth(calendar.date(byAdding: .month, value: -1, to: now)!).id])
        let comparison = try XCTUnwrap(november.comparison)
        XCTAssertEqual(comparison.unit, .month)
        XCTAssertEqual(comparison.spent, 300, accuracy: 0.001, "The one-off is left out")
        XCTAssertEqual(comparison.usual, 100, accuracy: 0.001)
        XCTAssertFalse(comparison.isAboutUsual)
        XCTAssertEqual(november.spent, 1300, "Out still includes the one-off")
    }

    func testNoComparisonWithoutEnoughHistory() throws {
        let now = date(2026, 12, 17)
        let transactions = [
            tx(.outflow, 40, date(2026, 12, 10), category: food),
            tx(.outflow, 25, date(2026, 12, 16), category: food),
            tx(.outflow, 15, date(2026, 12, 16, hour: 18), category: food),
        ]
        let result = summaries(transactions, now: now)
        let yesterday = try XCTUnwrap(result[TransactionGrouper.Period.yesterday.id])
        XCTAssertEqual(yesterday.spent, 40)
        XCTAssertNil(yesterday.comparison, "A week of history is too little for a usual day")
        XCTAssertNil(result[TransactionGrouper.Period.thisWeek.id]?.comparison, "Slices are never compared")
    }
}
