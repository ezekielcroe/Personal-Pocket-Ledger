//
//  ExportTests.swift
//  Pocket LedgerTests
//
//  CSV output and the backup file format.
//

import XCTest
@testable import Pocket_Ledger

final class ExportTests: XCTestCase {

    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func day(_ string: String, hour: Int = 12) -> Date {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: hour))!
    }

    // MARK: - CSV Escaping

    func testFieldsAreQuotedOnlyWhenNeeded() {
        XCTAssertEqual(CSVExporter.escape("Lunch"), "Lunch")
        XCTAssertEqual(CSVExporter.escape("Fish, chips"), "\"Fish, chips\"")
        XCTAssertEqual(CSVExporter.escape("The \"good\" one"), "\"The \"\"good\"\" one\"")
        XCTAssertEqual(CSVExporter.escape("Line\nbreak"), "\"Line\nbreak\"")
    }

    func testFormulasAreDefused() {
        XCTAssertEqual(CSVExporter.escape("=SUM(A1:A9)"), "'=SUM(A1:A9)")
        XCTAssertEqual(CSVExporter.escape("@home"), "'@home")
        XCTAssertEqual(CSVExporter.escape("-12.50"), "-12.50", "Negative amounts stay numbers")
        XCTAssertEqual(CSVExporter.escape("-ish"), "'-ish")
    }

    func testAmountsUseAPointAndTwoPlaces() {
        XCTAssertEqual(CSVExporter.amountString(Decimal(string: "1234.5")!), "1234.50")
        XCTAssertEqual(CSVExporter.amountString(Decimal(string: "0.125")!), "0.12")
        XCTAssertEqual(CSVExporter.amountString(-3), "-3.00")
    }

    // MARK: - CSV Content

    func testRowsFollowOptions() {
        let checking = Account(name: "Checking")
        let savings = Account(name: "Savings", targetAmount: 1000)
        let food = Category(name: "Food", type: .outflow)
        let plug = Category(name: Category.reconciliationAdjustmentName, type: .outflow, systemRole: .reconciliationAdjustment)
        let transfer = Category(name: "Transfer", type: .outflow, systemRole: .transfer)

        let lunch = Transaction(type: .outflow, accountID: checking.id, categoryID: food.id,
                                amount: 10, date: day("2026-03-05"), remark: "Lunch, with Sam")
        let lastDay = Transaction(type: .outflow, accountID: checking.id, categoryID: food.id,
                                  amount: 5, date: day("2026-03-31", hour: 23))
        let outside = Transaction(type: .outflow, accountID: checking.id, categoryID: food.id,
                                  amount: 7, date: day("2026-04-01", hour: 0))
        let adjustment = Transaction(type: .outflow, accountID: checking.id, categoryID: plug.id,
                                     amount: 1, date: day("2026-03-10"))
        let legOutID = UUID(), legInID = UUID()
        let legOut = Transaction(id: legOutID, linkedTransactionID: legInID, type: .outflow,
                                 accountID: checking.id, categoryID: transfer.id, amount: 50, date: day("2026-03-15"))
        let legIn = Transaction(id: legInID, linkedTransactionID: legOutID, type: .inflow,
                                accountID: savings.id, categoryID: transfer.id, amount: 50, date: day("2026-03-15"))
        let all = [lunch, lastDay, outside, adjustment, legOut, legIn]

        var exporter = CSVExporter(accounts: [checking, savings], categories: [food, plug, transfer])
        exporter.calendar = calendar

        var options = CSVExportOptions(startDate: day("2026-03-01"), endDate: day("2026-03-31"))
        XCTAssertEqual(exporter.transactions(from: all, options: options).count, 5,
                       "The whole last day is included; the next day isn't")

        options.includesTransfers = false
        options.includesAdjustments = false
        XCTAssertEqual(exporter.transactions(from: all, options: options).map(\.id), [lunch.id, lastDay.id])

        options.includesTransfers = true
        options.accountIDs = [savings.id]
        XCTAssertEqual(exporter.transactions(from: all, options: options).map(\.id), [legIn.id])

        let csv = exporter.csv(from: all, options: options)
        let lines = csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0], CSVExporter.header.joined(separator: ","))
        XCTAssertTrue(lines[1].contains(",Checking,"), "The transfer's other account is named")
        XCTAssertTrue(lines[1].contains(",50.00,50.00,"))

        options.accountIDs = nil
        let full = exporter.csv(from: all, options: options)
        XCTAssertTrue(full.contains("\"Lunch, with Sam\""))
        XCTAssertTrue(full.contains(",10.00,-10.00,"), "Outflows have a negative signed amount")
    }

    // MARK: - Backups

    func testArchiveRoundTrips() throws {
        let book = BookMetadata(name: "Business")
        let account = Account(name: "Till")
        let data = SavedData(accounts: [account], accountGroups: [], categories: [],
                             transactions: [], templates: [], insightPresets: [])
        let archive = BackupArchive(exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
                                    books: [ArchivedBook(book: book, data: data)])

        let contents = try BackupCoding.decode(try BackupCoding.encode(archive))
        XCTAssertFalse(contents.isSingleBookLegacyFile)
        XCTAssertEqual(contents.books.first?.book.id, book.id)
        XCTAssertEqual(contents.books.first?.data.accounts.first?.name, "Till")
        XCTAssertEqual(contents.exportedAt, archive.exportedAt)
    }

    func testOldSingleBookBackupsStillOpen() throws {
        let data = SavedData(accounts: [Account(name: "Wallet")], accountGroups: [], categories: [],
                             transactions: [], templates: [], insightPresets: [])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        let contents = try BackupCoding.decode(try encoder.encode(data))
        XCTAssertTrue(contents.isSingleBookLegacyFile)
        XCTAssertEqual(contents.books.count, 1)
        XCTAssertEqual(contents.books[0].data.accounts.first?.name, "Wallet")
    }

    func testGarbageIsRejected() {
        XCTAssertThrowsError(try BackupCoding.decode(Data("{\"hello\": 1}".utf8)))
    }

    func testBackupFileNamesCarryTheirDate() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let name = BackupService.fileName(for: date)
        XCTAssertEqual(BackupService.date(fromFileName: name), date)
        XCTAssertNil(BackupService.date(fromFileName: "holiday.json"))
    }
}
