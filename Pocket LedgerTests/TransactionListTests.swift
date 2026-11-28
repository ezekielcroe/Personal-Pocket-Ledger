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
}
