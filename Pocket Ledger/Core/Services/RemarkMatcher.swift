//
//  RemarkMatcher.swift
//  Pocket Ledger
//
//  The one definition of "this transaction matches this term", used by
//  Insights (buckets), the bucket editor's preview, and RemarkBucket.
//
//  Terms look across all four detail fields: Who, Place, Tags and the
//  Note. A transaction has two kinds of content:
//  - words — from every field: "Starbucks", "Joe's Coffee", "Orchard"
//  - tags — deliberate labels for why: its Tags, #tags in the Note, and an
//    older remark read as tags (see DetailFields)
//
//  Term syntax (case never matters):
//    star          words starting with "star"        Starbucks ✓  Mustard ✗
//    "bar"         exactly the word "bar"            Bar ✓        Barber ✗
//    joe's coffee  those words in order, the last    Joe's Coffeehouse ✓
//                  one by prefix
//    #work         exactly the tag work              work ✓       workout ✗
//    #date night   exactly the tag "date night"
//    *bean         anywhere in any field             Coffeebean ✓
//    who:sam       words in Who only                 Who: Sam ✓   Note: Sam ✗
//    place:ion     words in Place only
//
//  `nonisolated` because the project's default actor isolation is MainActor
//  and this runs inside InsightsEngine's background work.
//

import Foundation

// MARK: - Term

nonisolated enum RemarkTerm: Hashable, Sendable {
    /// Words in order; every word must be equal except the last, which
    /// matches by prefix unless `exact`.
    case words([String], exact: Bool)
    /// A hashtag, without "#", lowercased.
    case tag(String)
    /// Substring anywhere in the remark (the "*" escape hatch).
    case anywhere(String)
    /// Words in one field only ("who:" or "place:"), matched like `.words`.
    case field(DetailField, [String], exact: Bool)
}

nonisolated enum DetailField: String, Hashable, Sendable {
    case who, place
}

// MARK: - Tokens

/// A remark split once, so it can be checked against many terms cheaply.
nonisolated struct RemarkTokens: Sendable {
    let lowercased: String
    /// Lowercased words, punctuation trimmed. Tag bodies are included, so
    /// the term "coffee" also catches "#coffee".
    let words: [String]
    /// Lowercased tag keys without "#".
    let tags: Set<String>
    /// Words of the Who and Place fields, for "who:" and "place:" terms.
    var whoWords: [String] = []
    var placeWords: [String] = []
}

// MARK: - Matcher

nonisolated enum RemarkMatcher {

    // MARK: Parsing terms

    /// Parses one bucket or lookup term. Returns nil for empty input.
    static func parse(_ raw: String) -> RemarkTerm? {
        var text = normalized(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if text.hasPrefix("#") {
            // Tags may hold several words: "#date night".
            let body = DetailFields.key(String(text.dropFirst()))
                .trimmingCharacters(in: .punctuationCharacters.union(.symbols))
            return body.isEmpty ? nil : .tag(body)
        }

        for field in [DetailField.who, .place] where text.hasPrefix(field.rawValue + ":") {
            guard case .words(let words, let exact)? = parse(String(text.dropFirst(field.rawValue.count + 1))) else {
                return nil
            }
            return .field(field, words, exact: exact)
        }

        if text.hasPrefix("*") {
            let rest = text.drop(while: { $0 == "*" })
                .trimmingCharacters(in: CharacterSet(charactersIn: "*"))
                .trimmingCharacters(in: .whitespaces)
            return rest.isEmpty ? nil : .anywhere(rest)
        }

        var exact = false
        if text.count >= 2, text.hasPrefix("\""), text.hasSuffix("\"") {
            text = String(text.dropFirst().dropLast())
            exact = true
        }
        // A trailing "*" just restates the default prefix rule.
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "*"))

        let words = splitWords(text)
        return words.isEmpty ? nil : .words(words, exact: exact)
    }

    static func parse(_ raws: [String]) -> [RemarkTerm] {
        raws.compactMap(parse)
    }

    // MARK: Tokenizing remarks

    static func tokens(of remark: String) -> RemarkTokens {
        var tags = Set<String>()
        for token in remark.split(whereSeparator: { $0.isWhitespace }) where token.hasPrefix("#") {
            let body = tagBody(token.dropFirst())
            if !body.isEmpty { tags.insert(body) }
        }
        let lower = normalized(remark)
        return RemarkTokens(lowercased: lower,
                            words: splitWords(lower),
                            tags: tags)
    }

    /// Every field of a transaction, split once.
    static func tokens(of tx: Transaction) -> RemarkTokens {
        let base = tokens(of: tx.remark)
        guard DetailFields.hasFields(who: tx.who, place: tx.place, tags: tx.tags) else {
            // An older remark: its comma parts count as tags too.
            var tags = base.tags
            tags.formUnion(DetailFields.tags(fromRemark: tx.remark).map(DetailFields.key))
            return RemarkTokens(lowercased: base.lowercased, words: base.words, tags: tags)
        }
        let who = splitWords(normalized(tx.who.joined(separator: ", ")))
        let place = splitWords(normalized(tx.place))
        let tagWords = splitWords(normalized(tx.tags.joined(separator: ", ")))
        var tags = base.tags
        tags.formUnion(tx.tags.map(DetailFields.key))
        let all = [tx.who.joined(separator: ", "), tx.place, tx.tags.joined(separator: ", "), tx.remark]
        return RemarkTokens(lowercased: normalized(all.joined(separator: " | ")),
                            words: who + place + tagWords + base.words,
                            tags: tags, whoWords: who, placeWords: place)
    }

    // MARK: Matching

    static func matches(_ tokens: RemarkTokens, _ term: RemarkTerm) -> Bool {
        switch term {
        case .tag(let tag):
            return tokens.tags.contains(tag)

        case .anywhere(let text):
            return tokens.lowercased.contains(text)

        case .words(let termWords, let exact):
            return matches(words: tokens.words, termWords, exact: exact)

        case .field(.who, let termWords, let exact):
            return matches(words: tokens.whoWords, termWords, exact: exact)

        case .field(.place, let termWords, let exact):
            return matches(words: tokens.placeWords, termWords, exact: exact)
        }
    }

    /// The term's words appear in order; the last one by prefix unless exact.
    private static func matches(words: [String], _ termWords: [String], exact: Bool) -> Bool {
        guard let last = termWords.last, words.count >= termWords.count else { return false }
        let leading = termWords.dropLast()
        for start in 0...(words.count - termWords.count) {
            var ok = true
            for (offset, word) in leading.enumerated() where words[start + offset] != word {
                ok = false
                break
            }
            guard ok else { continue }
            let candidate = words[start + termWords.count - 1]
            if exact ? candidate == last : candidate.hasPrefix(last) { return true }
        }
        return false
    }

    /// True when the remark matches ANY of the terms.
    static func matches(_ tokens: RemarkTokens, anyOf terms: [RemarkTerm]) -> Bool {
        terms.contains { matches(tokens, $0) }
    }

    static func matches(_ remark: String, anyOf terms: [RemarkTerm]) -> Bool {
        guard !remark.isEmpty, !terms.isEmpty else { return false }
        return matches(tokens(of: remark), anyOf: terms)
    }

    static func matches(_ tx: Transaction, anyOf terms: [RemarkTerm]) -> Bool {
        guard !terms.isEmpty else { return false }
        return matches(tokens(of: tx), anyOf: terms)
    }

    // MARK: Hashtags for display

    /// The remark split into plain text and hashtags, in order, for styling
    /// tags differently. A "#" only starts a tag at the beginning of the
    /// remark or after whitespace, so "C#" and "no.#1" stay plain.
    static func segments(of remark: String) -> [(text: String, isTag: Bool)] {
        var result: [(text: String, isTag: Bool)] = []
        var plain = ""
        var index = remark.startIndex

        while index < remark.endIndex {
            let ch = remark[index]
            let atBoundary = index == remark.startIndex || remark[remark.index(before: index)].isWhitespace
            if ch == "#", atBoundary {
                var end = remark.index(after: index)
                while end < remark.endIndex, isTagCharacter(remark[end]) {
                    end = remark.index(after: end)
                }
                if end > remark.index(after: index) {
                    if !plain.isEmpty { result.append((text: plain, isTag: false)); plain = "" }
                    result.append((text: String(remark[index..<end]), isTag: true))
                    index = end
                    continue
                }
            }
            plain.append(ch)
            index = remark.index(after: index)
        }
        if !plain.isEmpty { result.append((text: plain, isTag: false)) }
        return result
    }

    /// Hashtags in a remark, as written (without "#").
    static func hashtags(in remark: String) -> [String] {
        segments(of: remark).filter { $0.isTag }.map { String($0.text.dropFirst()) }
    }

    // MARK: Helpers

    /// Lowercased, with curly apostrophes made straight: iOS Smart
    /// Punctuation types "Joe’s", and the term "joe's" should still match.
    static func normalized(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
    }

    static func isTagCharacter(_ ch: Character) -> Bool {
        ch.isLetter || ch.isNumber || ch == "_" || ch == "-"
    }

    /// The tag characters at the start of `text`, lowercased.
    private static func tagBody<S: StringProtocol>(_ text: S) -> String {
        String(text.prefix(while: { isTagCharacter($0) })).lowercased()
    }

    /// Words split on whitespace and common separators, with surrounding
    /// punctuation trimmed. Internal apostrophes survive ("joe's").
    static func splitWords(_ text: String) -> [String] {
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "/,;:+&()[]{}|-"))
        let trimSet = CharacterSet.punctuationCharacters.union(.symbols)
        return text
            .components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: trimSet) }
            .filter { !$0.isEmpty }
    }
}

// MARK: - Corpus (bucket editor preview)

/// Every distinct set of details (Who, Place, Tags, Note) with how many
/// transactions use it, tokenized once, so the bucket editor can preview
/// matches on each keystroke.
nonisolated struct RemarkCorpus: Sendable {
    struct Entry: Sendable {
        let remark: String
        let tokens: RemarkTokens
        let count: Int
    }

    let entries: [Entry]

    /// - Parameter plugCategoryIDs: plugs are skipped. Transfer pairs are
    ///   counted once, by their outflow leg.
    init(transactions: [Transaction], plugCategoryIDs: Set<UUID>) {
        var counts: [String: (remark: String, tokens: RemarkTokens, count: Int)] = [:]
        for tx in transactions {
            if tx.linkedTransactionID != nil {
                guard case .outflow = tx.type else { continue }
            } else if plugCategoryIDs.contains(tx.categoryID) {
                continue
            }
            let display = Self.display(tx)
            guard !display.isEmpty else { continue }
            let key = display.lowercased()
            if counts[key] == nil {
                counts[key] = (display, RemarkMatcher.tokens(of: tx), 0)
            }
            counts[key]?.count += 1
        }
        entries = counts.values
            .map { Entry(remark: $0.remark, tokens: $0.tokens, count: $0.count) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.remark < $1.remark }
    }

    /// "Sam · ION Orchard · #work · Note": every field that has a value.
    static func display(_ tx: Transaction) -> String {
        let tags = tx.tags.map { "#" + $0 }.joined(separator: " ")
        return [DetailFields.text(of: tx.who), tx.place, tags,
                tx.remark.trimmingCharacters(in: .whitespacesAndNewlines)]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// Transactions matching a single term.
    func count(matching term: RemarkTerm) -> Int {
        entries.reduce(0) { RemarkMatcher.matches($1.tokens, term) ? $0 + $1.count : $0 }
    }

    /// Distinct remarks matching any term, most used first.
    func entries(matchingAnyOf terms: [RemarkTerm]) -> [Entry] {
        guard !terms.isEmpty else { return [] }
        return entries.filter { RemarkMatcher.matches($0.tokens, anyOf: terms) }
    }
}
