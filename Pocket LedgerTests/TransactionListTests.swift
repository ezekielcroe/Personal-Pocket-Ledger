//
//  TransactionListTests.swift
//  Pocket LedgerTests
//

import XCTest
@testable import Pocket_Ledger

@MainActor
final class TransactionListTests: XCTestCase {

    func testArchiveCutoffMatchesTheThreeMonthSections() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 9))!
        let cutoff = TransactionListView.archiveCutoff(now: now, calendar: calendar)
        // Sections cover November, October and September, so 31 August
        // belongs to Archived and 1 September doesn't.
        XCTAssertEqual(cutoff, calendar.date(from: DateComponents(year: 2026, month: 9, day: 1)))
    }

    func testBulkDeleteRemovesTransferPartnersAndRefreshesBalances() {
        let accounts = AccountStore()
        let store = TransactionStore()
        store.accountStore = accounts
        accounts.transactionStore = store

        accounts.addAccount(name: "Checking", initialAmount: 100)
        accounts.addAccount(name: "Savings", initialAmount: 0, targetAmount: 1000)
        let checking = accounts.accounts[0].id, savings = accounts.accounts[1].id
        let outID = UUID(), inID = UUID()
        store.addTransaction(id: outID, linkedTransactionID: inID, type: .outflow, accountID: checking,
                             categoryID: UUID(), amount: 40, date: Date(), isOutlier: false, remark: "")
        store.addTransaction(id: inID, linkedTransactionID: outID, type: .inflow, accountID: savings,
                             categoryID: UUID(), amount: 40, date: Date(), isOutlier: false, remark: "")
        XCTAssertEqual(accounts.balances[checking], 60)

        store.deleteTransactions(withIDs: [outID])
        XCTAssertTrue(store.transactions.isEmpty, "Deleting one leg removes the whole transfer")
        XCTAssertEqual(accounts.balances[checking], 100)
        XCTAssertEqual(accounts.balances[savings], 0)
    }

    // MARK: - Transfers

    func testTransfersAreTwoLinkedLegsThatEditTogether() {
        let accounts = AccountStore(), store = TransactionStore()
        store.accountStore = accounts
        accounts.transactionStore = store
        accounts.addAccount(name: "Checking", initialAmount: 100)
        accounts.addAccount(name: "Savings", initialAmount: 0)
        accounts.addAccount(name: "Cash", initialAmount: 0)
        let checking = accounts.accounts[0].id, savings = accounts.accounts[1].id, cash = accounts.accounts[2].id

        store.addTransfer(from: checking, to: savings, amount: 30, date: Date(), remark: "Rainy day")
        XCTAssertEqual(store.transactions.count, 2)
        let out = store.transactions.first { $0.type == .outflow }!, into = store.transactions.first { $0.type == .inflow }!
        XCTAssertEqual(out.linkedTransactionID, into.id)
        XCTAssertEqual(into.linkedTransactionID, out.id)
        XCTAssertEqual(store.systemCategoryIDs(for: .transfer), [out.categoryID, into.categoryID])
        XCTAssertEqual(accounts.balances[checking], 70)
        XCTAssertEqual(accounts.balances[savings], 30)

        // Editing from the inflow leg still treats the outflow leg as From.
        store.updateTransfer(into, from: checking, to: cash, amount: 50, date: Date(), isOutlier: false, remark: "Float")
        XCTAssertEqual(accounts.balances[checking], 50)
        XCTAssertEqual(accounts.balances[savings], 0)
        XCTAssertEqual(accounts.balances[cash], 50)
        XCTAssertTrue(store.transactions.allSatisfy { $0.remark == "Float" && $0.amount == 50 })
    }

    // MARK: - Grouping

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func at(_ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        utc.date(from: DateComponents(year: 2026, month: m, day: d, hour: h))!
    }

    func testTransactionsLandInTheRightSections() {
        let now = at(11, 28, 18)
        let account = UUID(), category = UUID()
        func tx(_ date: Date) -> Transaction {
            Transaction(type: .outflow, accountID: account, categoryID: category, amount: 1, date: date)
        }
        let all = [tx(at(11, 30)), tx(at(11, 28)), tx(at(11, 27)), tx(at(11, 24)), tx(at(11, 2)),
                   tx(at(10, 15)), tx(at(9, 1, 0)), tx(at(8, 31, 23))]

        let names = TransactionGrouper.groups(for: all, categories: [], accounts: [], searchText: "",
                                              showsArchived: false, now: now, calendar: utc).map(\.period)
        XCTAssertEqual(names, [.future, .today, .yesterday, .thisWeek, .thisMonth,
                               .lastMonth(utc.date(byAdding: .month, value: -1, to: now)!),
                               .twoMonthsAgo(utc.date(byAdding: .month, value: -2, to: now)!)],
                       "31 August is archived and hidden")

        let withArchive = TransactionGrouper.groups(for: all, categories: [], accounts: [], searchText: "",
                                                    showsArchived: true, now: now, calendar: utc)
        XCTAssertEqual(withArchive.last?.period, .archived)
        XCTAssertEqual(withArchive.flatMap(\.transactions).count, all.count, "Every transaction is in a section")
    }

    func testSearchFindsArchivedTransactionsByRemarkCategoryAccountOrAmount() {
        let now = at(11, 28)
        let food = Category(name: "Food", type: .outflow)
        let wallet = Account(name: "Wallet")
        let old = Transaction(type: .outflow, accountID: wallet.id, categoryID: food.id, amount: 12.5,
                              date: at(1, 5), remark: "Ramen")
        func search(_ text: String) -> Int {
            TransactionGrouper.groups(for: [old], categories: [food], accounts: [wallet], searchText: text,
                                      showsArchived: false, now: now, calendar: utc)
                .flatMap(\.transactions).count
        }
        XCTAssertEqual(search("ramen"), 1)
        XCTAssertEqual(search("FOOD"), 1)
        XCTAssertEqual(search("wall"), 1)
        XCTAssertEqual(search("12.5"), 1)
        XCTAssertEqual(search("12"), 1)
        XCTAssertEqual(search("sushi"), 0)
    }

    func testNetFlowIgnoresTransfers() {
        let id = UUID()
        let group = TransactionGrouper.Group(period: .today, transactions: [
            Transaction(type: .inflow, accountID: id, categoryID: id, amount: 10),
            Transaction(type: .outflow, accountID: id, categoryID: id, amount: 4),
            Transaction(type: .transfer, accountID: id, categoryID: id, amount: 100)])
        XCTAssertEqual(group.netFlow, 6)
    }
}
