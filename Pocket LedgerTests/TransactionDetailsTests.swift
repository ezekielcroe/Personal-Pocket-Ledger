//
//  TransactionDetailsTests.swift
//  Pocket LedgerTests
//
//  Who, Place and Tags: how they are typed, how older remarks are read,
//  and how they travel through files and iCloud without older builds
//  stripping them.
//

import XCTest
@testable import Pocket_Ledger

final class TransactionDetailsTests: XCTestCase {

    private let account = UUID(), food = UUID()
    private let date = Date(timeIntervalSince1970: 1_700_000_100)

    private func tx(remark: String = "", who: [String] = [], place: String = "", tags: [String] = []) -> Transaction {
        Transaction(type: .outflow, accountID: account, categoryID: food, amount: 8,
                    date: date, remark: remark, who: who, place: place, tags: tags)
    }

    // MARK: Typing

    func testListSplitsOnCommasTrimsAndDropsRepeats() {
        XCTAssertEqual(DetailFields.list(from: " Sam,  Joe ,, sam , date  night"), ["Sam", "Joe", "date night"])
        XCTAssertEqual(DetailFields.list(from: "   "), [])
    }

    // MARK: Older remarks

    func testOlderRemarkIsReadAsTags() {
        XCTAssertEqual(DetailFields.tags(fromRemark: "Starbucks"), ["Starbucks"])
        XCTAssertEqual(DetailFields.tags(fromRemark: "#date night, work"), ["date night", "work"])
        XCTAssertEqual(DetailFields.tags(fromRemark: "Starbucks #coffee"), ["Starbucks", "coffee"])
        XCTAssertEqual(DetailFields.tags(fromRemark: "#a #b"), ["a", "b"])
    }

    func testNewFieldsAlsoCountHashtagsInTheNote() {
        let t = tx(remark: "for the #team lunch", who: ["Lau Pa Sat"], tags: ["work"])
        XCTAssertEqual(DetailFields.effectiveTags(of: t), ["work", "team"])
        // A plain note on a transaction with new fields is not a tag.
        XCTAssertEqual(DetailFields.effectiveTags(of: tx(remark: "nice", who: ["Sam"])), [])
    }

    func testPayeeIsFirstWhoOrFirstOlderTag() {
        XCTAssertEqual(DetailFields.payee(of: tx(who: ["Netflix", "Sam"])), "Netflix")
        XCTAssertEqual(DetailFields.payee(of: tx(remark: "Spotify, music")), "Spotify")
        XCTAssertNil(DetailFields.payee(of: tx(remark: "note", tags: ["x"])))
    }

    // MARK: Bucket terms

    func testTermsLookAcrossEveryField() {
        let t = tx(remark: "team lunch", who: ["Lau Pa Sat"], place: "Raffles Place", tags: ["date night"])
        func m(_ term: String) -> Bool { RemarkMatcher.matches(t, anyOf: RemarkMatcher.parse([term])) }
        XCTAssertTrue(m("lau pa"))
        XCTAssertTrue(m("raffles"))
        XCTAssertTrue(m("lunch"))
        XCTAssertTrue(m("#date night"))
        XCTAssertFalse(m("#date"))
        XCTAssertTrue(m("who:lau"))
        XCTAssertFalse(m("who:raffles"))
        XCTAssertTrue(m("place:raffles"))
    }

    func testOlderRemarkPartsMatchAsTags() {
        let t = tx(remark: "Starbucks, #coffee")
        XCTAssertTrue(RemarkMatcher.matches(t, anyOf: RemarkMatcher.parse(["#starbucks"])))
        XCTAssertTrue(RemarkMatcher.matches(t, anyOf: RemarkMatcher.parse(["#coffee"])))
    }

    // MARK: Files

    func testFileWritesDetailsBesideTransactionsAndJoinsThemBack() throws {
        let t = tx(remark: "Note", who: ["Sam", "Joe"], place: "ION Orchard, Level 4", tags: ["date night"])
        let plain = tx(remark: "Plain")
        let data = SavedTransactionData(transactions: [t, plain], categories: [], templates: [],
                                        insightPresets: [])
        let json = try JSONEncoder().encode(data)
        let object = try JSONSerialization.jsonObject(with: json) as! [String: Any]
        let txs = object["transactions"] as! [[String: Any]]
        XCTAssertNil(txs[0]["who"], "Who must not be part of the transaction's own JSON")
        XCTAssertEqual((object["transactionDetails"] as! [Any]).count, 1, "Only transactions with details get a record")

        let decoded = try JSONDecoder().decode(SavedTransactionData.self, from: json)
        XCTAssertEqual(decoded.transactions, [t, plain])
        XCTAssertEqual(decoded.orphanDetails, [])
    }

    func testOlderFileLoadsUnchanged() throws {
        let json = """
        {"transactions":[{"id":"\(UUID().uuidString)","type":"outflow","accountID":"\(account.uuidString)",
        "categoryID":"\(food.uuidString)","amount":3,"date":0,"remark":"Coffee"}]}
        """
        let decoded = try JSONDecoder().decode(SavedTransactionData.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.transactions.first?.remark, "Coffee")
        XCTAssertEqual(decoded.transactions.first?.who, [])
    }

    func testUnknownKeysSurviveARoundTrip() throws {
        let json = """
        {"id":"\(UUID().uuidString)","type":"outflow","accountID":"\(account.uuidString)",
        "categoryID":"\(food.uuidString)","amount":3,"date":0,"futureKey":{"a":[1,true,"x",null]}}
        """
        let decoded = try JSONDecoder().decode(Transaction.self, from: Data(json.utf8))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let reencoded = String(decoding: try encoder.encode(decoded), as: UTF8.self)
        XCTAssertTrue(reencoded.contains(#""futureKey":{"a":[1,true,"x",null]}"#), reencoded)
    }

    func testTemplatesWithoutDetailsKeepTheirBytes() throws {
        let template = TransactionTemplate(name: "Coffee", type: .outflow, remark: "Kopi")
        let json = String(decoding: try JSONEncoder().encode(template), as: UTF8.self)
        XCTAssertFalse(json.contains("who"))
        var withWho = template
        withWho.who = ["Sam"]
        let decoded = try JSONDecoder().decode(TransactionTemplate.self, from: JSONEncoder().encode(withWho))
        XCTAssertEqual(decoded.who, ["Sam"])
    }

    // MARK: Sync

    private func book(_ transactions: [Transaction]) -> BookSnapshot {
        var snapshot = BookSnapshot(book: BookMetadata(name: "B", created: date))
        snapshot.transactions = transactions
        return snapshot
    }

    func testDetailsTravelInTheirOwnRecord() throws {
        let t = tx(who: ["Sam"])
        let payloads = try book([t]).payloads()
        let name = SyncCoding.recordName(.transactionDetails, t.id)
        XCTAssertNotNil(payloads[name])
        XCTAssertEqual(SyncCoding.parse(recordName: name)?.0, .transactionDetails)
        let transactionJSON = String(decoding: payloads[SyncCoding.recordName(.transaction, t.id)]!.data, as: UTF8.self)
        XCTAssertFalse(transactionJSON.contains("Sam"))
    }

    func testAnOlderBuildsEditKeepsTheDetails() throws {
        let t = tx(who: ["Sam"], tags: ["work"])
        var snapshot = book([t])
        // An older build changes the amount and uploads the transaction record.
        var edited = t
        edited.amount = 99
        edited.details = TransactionDetails(id: t.id)
        snapshot.apply([.upsert(.transaction, try SyncCoding.encoder().encode(edited))])
        XCTAssertEqual(snapshot.transactions.first?.amount, 99)
        XCTAssertEqual(snapshot.transactions.first?.who, ["Sam"])
        XCTAssertEqual(snapshot.transactions.first?.tags, ["work"])
    }

    func testDetailsArrivingBeforeTheirTransactionAreKept() throws {
        let t = tx(who: ["Sam"])
        var snapshot = book([])
        snapshot.apply([.upsert(.transactionDetails, try SyncCoding.encoder().encode(t.details))])
        XCTAssertEqual(snapshot.orphanDetails.map(\.id), [t.id])
        // Still uploaded as-is, so the next diff doesn't delete it.
        XCTAssertNotNil(try snapshot.payloads()[SyncCoding.recordName(.transactionDetails, t.id)])

        var bare = t
        bare.details = TransactionDetails(id: t.id)
        snapshot.apply([.upsert(.transaction, try SyncCoding.encoder().encode(bare))])
        XCTAssertEqual(snapshot.transactions.first?.who, ["Sam"])
        XCTAssertEqual(snapshot.orphanDetails, [])
    }

    func testDeletingTheTransactionDropsItsDetails() throws {
        let t = tx(who: ["Sam"])
        var snapshot = book([t])
        snapshot.apply([.delete(.transaction, t.id)])
        XCTAssertNil(try snapshot.payloads()[SyncCoding.recordName(.transactionDetails, t.id)])
    }
}
