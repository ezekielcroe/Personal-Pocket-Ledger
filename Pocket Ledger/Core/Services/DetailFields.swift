//
//  DetailFields.swift
//  Pocket Ledger
//
//  The rules for Who, Place, Tags and Note:
//  - Who and Tags hold several values, separated by commas when typed.
//  - Place holds one value; a comma is part of the text.
//  - Values keep the user's casing and compare case-insensitively.
//  - A transaction with no Who, Place or Tags has its remark (the Note)
//    read as tags: split on commas, a leading "#" removed. Nothing is
//    rewritten. Transactions that do use the new fields also count #tags
//    written in the Note.
//  - The payee (for recurring bills and visit counts) is the first Who, or
//    for an older remark its first tag.
//

import Foundation

nonisolated enum DetailFields {

    // MARK: Typing and display

    /// "Sam, Joe ,, sam" → ["Sam", "Joe"]: trimmed, empty parts dropped,
    /// repeats (ignoring case) dropped.
    static func list(from text: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for part in text.split(separator: ",") {
            let value = clean(String(part))
            guard !value.isEmpty, seen.insert(key(value)).inserted else { continue }
            result.append(value)
        }
        return result
    }

    /// The text a list field shows: values joined with ", ".
    static func text(of values: [String]) -> String {
        values.joined(separator: ", ")
    }

    /// Trimmed, with runs of whitespace collapsed to one space.
    static func clean(_ value: String) -> String {
        value.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// The comparison key: lowercased, curly apostrophes straightened.
    static func key(_ value: String) -> String {
        RemarkMatcher.normalized(clean(value))
    }

    // MARK: Reading a transaction

    static func hasFields(who: [String], place: String, tags: [String]) -> Bool {
        !who.isEmpty || !place.isEmpty || !tags.isEmpty
    }

    /// The tags Insights counts for a transaction (see the header).
    static func effectiveTags(who: [String], place: String, tags: [String], note: String) -> [String] {
        if hasFields(who: who, place: place, tags: tags) {
            return deduplicated(tags + RemarkMatcher.hashtags(in: note))
        }
        return Self.tags(fromRemark: note)
    }

    static func effectiveTags(of tx: Transaction) -> [String] {
        effectiveTags(who: tx.who, place: tx.place, tags: tx.tags, note: tx.remark)
    }

    /// An older remark read as tags. Each comma-separated part becomes one
    /// tag with any leading "#" removed ("#date night" → "date night").
    /// Hashtags inside a part also count on their own, so
    /// "Starbucks #coffee" gives "Starbucks" and "coffee".
    static func tags(fromRemark remark: String) -> [String] {
        var result: [String] = []
        for rawPart in remark.split(separator: ",") {
            let part = clean(String(rawPart))
            guard !part.isEmpty else { continue }
            let segments = RemarkMatcher.segments(of: part)
            let inner = segments.filter(\.isTag).map { String($0.text.dropFirst()) }
            let plain = clean(segments.filter { !$0.isTag }.map(\.text).joined())

            if part.hasPrefix("#"), inner.count == 1, !plain.isEmpty {
                // One leading tag followed by words: a multi-word tag.
                result.append(clean(String(part.dropFirst())))
            } else {
                if !plain.isEmpty { result.append(plain) }
                result.append(contentsOf: inner)
            }
        }
        return deduplicated(result)
    }

    /// The payee: the first Who value, or for an older remark its first tag.
    static func payee(of tx: Transaction) -> String? {
        if let first = tx.who.first { return first }
        guard !hasFields(who: tx.who, place: tx.place, tags: tx.tags) else { return nil }
        return tags(fromRemark: tx.remark).first
    }

    /// The main line of a transaction row: Who, else the Note.
    static func primaryText(of tx: Transaction) -> String {
        tx.who.isEmpty ? tx.remark : text(of: tx.who)
    }

    private static func deduplicated(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { !$0.isEmpty && seen.insert(key($0)).inserted }
    }
}
