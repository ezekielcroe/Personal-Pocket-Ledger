//
//  SyncRecordsTests.swift
//  Pocket LedgerTests
//
//  The CloudKit-free parts of iCloud sync: record naming, stable payloads,
//  applying remote changes, and spotting local changes.
//

import XCTest
@testable import Pocket_Ledger

final class SyncRecordsTests: XCTestCase {

    private func makeBook() -> BookSnapshot {
        // Whole-second dates: stored JSON keeps seconds, not fractions.
        let account = Account(name: "Checking", initialAmount: 100, created: Date(timeIntervalSince1970: 1_700_000_000))
        let category = Category(name: "Food", type: .outflow, emoji: "🍱")
        var snapshot = BookSnapshot(book: BookMetadata(name: "Personal", created: Date(timeIntervalSince1970: 1_700_000_000)))
        snapshot.accounts = [account]
        snapshot.categories = [category]
        snapshot.transactions = [
            Transaction(type: .outflow, accountID: account.id, categoryID: category.id,
                        amount: 12.5, date: Date(timeIntervalSince1970: 1_700_000_100), remark: "Lunch")
        ]
        return snapshot
    }

    func testRecordNamesRoundTrip() {
        let id = UUID()
        let name = SyncCoding.recordName(.transaction, id)
        XCTAssertEqual(name, "Transaction.\(id.uuidString)")
        let parsed = SyncCoding.parse(recordName: name)
        XCTAssertEqual(parsed?.0, .transaction)
        XCTAssertEqual(parsed?.1, id)

        XCTAssertEqual(SyncCoding.parse(recordName: SyncCoding.bookRecordName)?.0, .book)
        XCTAssertNil(SyncCoding.parse(recordName: "Nonsense.123"))
    }

    func testPayloadsCoverEveryItemAndTheBook() throws {
        let payloads = try makeBook().payloads()
        XCTAssertEqual(payloads.count, 4) // book + account + category + transaction
        XCTAssertNotNil(payloads[SyncCoding.bookRecordName])
    }

    func testPayloadsAreStableAcrossEncodes() throws {
        var book = makeBook()
        book.insightPresets = [InsightPreset(name: "No rent",
                                             excludedAccountIDs: Set((0..<8).map { _ in UUID() }),
                                             excludedCategoryIDs: Set((0..<8).map { _ in UUID() }))]
        let first = try book.payloads().mapValues(\.hash)
        let second = try book.payloads().mapValues(\.hash)
        XCTAssertEqual(first, second, "Sets must encode in a fixed order or sync would see phantom changes")
    }

    func testLastOpenedIsNotSynced() throws {
        var book = makeBook()
        let before = try book.payloads()[SyncCoding.bookRecordName]?.hash
        book.book.lastOpened = Date().addingTimeInterval(1000)
        XCTAssertEqual(try book.payloads()[SyncCoding.bookRecordName]?.hash, before)
    }

    func testApplyingUpsertsAndDeletes() throws {
        let original = makeBook()
        var other = BookSnapshot(book: original.book)
        let payloads = try original.payloads()

        other.apply(payloads.values.map { .upsert($0.type, $0.data) })
        XCTAssertEqual(other.transactions, original.transactions)
        XCTAssertEqual(other.accounts, original.accounts)
        XCTAssertEqual(other.categories, original.categories)

        // An edit replaces, rather than duplicates.
        var edited = original.transactions[0]
        edited.remark = "Dinner"
        other.apply([.upsert(.transaction, try SyncCoding.encoder().encode(edited))])
        XCTAssertEqual(other.transactions.count, 1)
        XCTAssertEqual(other.transactions[0].remark, "Dinner")

        other.apply([.delete(.transaction, edited.id)])
        XCTAssertTrue(other.transactions.isEmpty)
    }

    func testBookRecordRenamesBook() throws {
        var book = makeBook()
        let info = SyncedBookInfo(name: "Household", created: book.book.created)
        book.apply([.upsert(.book, try SyncCoding.encoder().encode(info))])
        XCTAssertEqual(book.book.name, "Household")
    }

    func testUndecodablePayloadIsSkipped() {
        var book = makeBook()
        book.apply([.upsert(.transaction, Data("not json".utf8))])
        XCTAssertEqual(book.transactions.count, 1)
    }

    // MARK: - Diff

    func testEverythingIsNewOnFirstDiff() throws {
        let payloads = try makeBook().payloads()
        let diff = SyncDiff.compute(payloads: payloads, metas: [:])
        XCTAssertEqual(Set(diff.recordsToSave), Set(payloads.keys))
        XCTAssertTrue(diff.recordsToDelete.isEmpty)
        XCTAssertTrue(diff.metas.values.allSatisfy { $0.pendingHash != nil && $0.localModifiedAt != nil })
    }

    func testConfirmedRecordsAreLeftAlone() throws {
        let payloads = try makeBook().payloads()
        let metas = payloads.mapValues { RecordSyncMeta(confirmedHash: $0.hash) }
        let diff = SyncDiff.compute(payloads: payloads, metas: metas)
        XCTAssertTrue(diff.isEmpty)
    }

    func testEditAndDeleteAreDetected() throws {
        var book = makeBook()
        let metas = try book.payloads().mapValues { RecordSyncMeta(confirmedHash: $0.hash) }

        book.transactions[0].amount = 99
        let removedCategory = book.categories.removeFirst()

        let diff = SyncDiff.compute(payloads: try book.payloads(), metas: metas)
        XCTAssertEqual(diff.recordsToSave, [SyncCoding.recordName(.transaction, book.transactions[0].id)])
        XCTAssertEqual(diff.recordsToDelete, [SyncCoding.recordName(.category, removedCategory.id)])
    }

    func testPendingTimeIsKeptWhileContentIsUnchanged() throws {
        let payloads = try makeBook().payloads()
        let earlier = Date(timeIntervalSince1970: 1)
        let first = SyncDiff.compute(payloads: payloads, metas: [:], now: earlier)
        let second = SyncDiff.compute(payloads: payloads, metas: first.metas, now: Date())
        XCTAssertTrue(second.metas.values.allSatisfy { $0.localModifiedAt == earlier },
                      "Re-diffing the same content must not make a pending edit look newer")
        XCTAssertEqual(Set(second.recordsToSave), Set(payloads.keys), "Still queued until the server confirms")
    }

    func testRevertingToServerVersionCancelsUpload() throws {
        let book = makeBook()
        let payloads = try book.payloads()
        let name = SyncCoding.recordName(.transaction, book.transactions[0].id)
        var metas = payloads.mapValues { RecordSyncMeta(confirmedHash: $0.hash) }
        metas[name]?.pendingHash = "something-else"
        metas[name]?.localModifiedAt = Date()

        let diff = SyncDiff.compute(payloads: payloads, metas: metas)
        XCTAssertEqual(diff.savesToCancel, [name])
        XCTAssertNil(diff.metas[name]?.pendingHash)
    }

    func testUntouchedStarterBook() {
        var book = BookSnapshot(book: BookMetadata(name: "Personal"))
        book.accounts = AccountStore.sampleAccountNames.map { Account(name: $0) }
        book.categories = Category.starterSet
        XCTAssertTrue(book.isUntouchedStarterBook)

        book.categories.append(Category(name: "Pets", type: .outflow))
        XCTAssertFalse(book.isUntouchedStarterBook, "A category of the user's own counts as use")
        book.categories.removeLast()

        book.accounts.append(Account(name: "My Real Bank"))
        XCTAssertFalse(book.isUntouchedStarterBook)
    }
}
