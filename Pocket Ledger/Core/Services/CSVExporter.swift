//
//  CSVExporter.swift
//  Pocket Ledger
//
//  Builds a spreadsheet-friendly CSV of transactions. Fields are quoted per
//  RFC 4180, so notes with commas, quotes or line breaks survive intact.
//

import Foundation

nonisolated struct CSVExportOptions: Equatable, Sendable {
    /// First and last day to include (whole days, in the current calendar).
    var startDate: Date
    var endDate: Date
    /// Only these accounts, or every account when nil.
    var accountIDs: Set<UUID>? = nil
    var includesTransfers = true
    var includesAdjustments = true
}

nonisolated struct CSVExporter {
    let accounts: [Account]
    let categories: [Category]
    var calendar: Calendar = .current

    static let header = [
        "Date", "Type", "Account", "Account Type", "Category", "Category Type",
        "Who", "Place", "Tags", "Note", "Amount", "Signed Amount", "Transfer Account", "One-off", "ID"
    ]

    /// Transactions the options select, oldest first.
    func transactions(from all: [Transaction], options: CSVExportOptions) -> [Transaction] {
        let start = calendar.startOfDay(for: options.startDate)
        let endDay = calendar.startOfDay(for: options.endDate)
        let end = calendar.date(byAdding: .day, value: 1, to: endDay) ?? endDay
        let adjustmentIDs = Set(categories.filter { $0.systemRole == .reconciliationAdjustment }.map(\.id))

        return all
            .filter { $0.date >= start && $0.date < end }
            .filter { options.accountIDs?.contains($0.accountID) ?? true }
            .filter { options.includesTransfers || $0.linkedTransactionID == nil }
            .filter { options.includesAdjustments || !adjustmentIDs.contains($0.categoryID) }
            .sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }
    }

    func csv(from all: [Transaction], options: CSVExportOptions) -> String {
        let selected = transactions(from: all, options: options)
        let accountsByID = Dictionary(accounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let categoriesByID = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        var lines = [Self.header.map(Self.escape).joined(separator: ",")]
        for tx in selected {
            let account = accountsByID[tx.accountID]
            let category = categoriesByID[tx.categoryID]
            let partnerAccount = tx.linkedTransactionID
                .flatMap { byID[$0] }
                .flatMap { accountsByID[$0.accountID] }
            let signed = tx.type == .outflow ? -tx.amount : tx.amount

            let fields = [
                Self.dateString(tx.date),
                tx.type.rawValue.capitalized,
                account?.name ?? "Unknown",
                account?.accountType.rawValue ?? "",
                category?.name ?? "Unknown",
                category?.type.rawValue.capitalized ?? "",
                DetailFields.text(of: tx.who),
                tx.place,
                DetailFields.text(of: tx.tags),
                tx.remark,
                Self.amountString(tx.amount),
                Self.amountString(signed),
                partnerAccount?.name ?? "",
                tx.isOutlier ? "Yes" : "",
                tx.id.uuidString
            ]
            lines.append(fields.map(Self.escape).joined(separator: ","))
        }
        // CRLF line endings, as RFC 4180 and Excel expect.
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    // MARK: - Formatting

    static func escape(_ field: String) -> String {
        let needsQuotes = field.contains { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }
        // A leading =, +, - or @ makes spreadsheets run the cell as a
        // formula, so remarks like "=SUM(...)" are prefixed with a quote.
        var value = field
        if let first = value.first, "=+@".contains(first) || (first == "-" && !isPlainNumber(value)) {
            value = "'" + value
        }
        guard needsQuotes else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func isPlainNumber(_ value: String) -> Bool {
        value.wholeMatch(of: /-?[0-9]+(\.[0-9]+)?/) != nil
    }

    /// Plain decimal with two places and a "." separator, whatever the
    /// device's region, so spreadsheets read it as a number.
    static func amountString(_ amount: Decimal) -> String {
        var value = amount
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 2, .bankers)
        return amountFormatter.string(from: rounded as NSDecimalNumber) ?? "\(rounded)"
    }

    static func dateString(_ date: Date) -> String {
        dateFormatter.string(from: date)
    }

    private static let amountFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.minimumIntegerDigits = 1
        return formatter
    }()

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
