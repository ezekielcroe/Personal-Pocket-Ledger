//
//  TransactionGrouper.swift
//  Pocket Ledger
//
//  Filters and sorts transactions into the Transactions tab's sections:
//  Upcoming, Today, Yesterday, This Week, This Month, the two months
//  before, and Archived. Pure, so it runs off the main thread and can be
//  tested.
//

import Foundation

nonisolated enum TransactionGrouper {

    enum Period: Hashable, Sendable {
        case future
        case today
        case yesterday
        case thisWeek           // 2 days ago through 7 days ago
        case thisMonth          // Earlier this month (after this week)
        case lastMonth(Date)    // Previous calendar month
        case twoMonthsAgo(Date) // Two calendar months ago
        case archived           // Before the three months shown

        var displayName: String {
            switch self {
            case .future:                 return "Upcoming"
            case .today:                  return "Today"
            case .yesterday:              return "Yesterday"
            case .thisWeek:               return "This Week"
            case .thisMonth:              return "This Month"
            case .lastMonth(let date),
                 .twoMonthsAgo(let date): return Formatters.monthName.string(from: date)
            case .archived:               return "Archived"
            }
        }

        /// Stable across rebuilds, so collapsed sections stay collapsed.
        var id: GroupID {
            switch self {
            case .future:                  return GroupID(value: "future")
            case .today:                   return GroupID(value: "today")
            case .yesterday:               return GroupID(value: "yesterday")
            case .thisWeek:                return GroupID(value: "thisWeek")
            case .thisMonth:               return GroupID(value: "thisMonth")
            case .lastMonth(let date):     return GroupID(value: "lastMonth-\(Formatters.yearMonthKey.string(from: date))")
            case .twoMonthsAgo(let date):  return GroupID(value: "twoMonthsAgo-\(Formatters.yearMonthKey.string(from: date))")
            case .archived:                return GroupID(value: "archived")
            }
        }
    }

    struct GroupID: Hashable, Sendable {
        let value: String
    }

    struct Group: Identifiable, Sendable {
        let period: Period
        let transactions: [Transaction]

        var id: GroupID { period.id }
        var displayName: String { period.displayName }

        /// Inflows minus outflows; transfers are net zero.
        var netFlow: Decimal {
            transactions.reduce(Decimal.zero) { total, tx in
                switch tx.type {
                case .inflow:   return total + tx.amount
                case .outflow:  return total - tx.amount
                case .transfer: return total
                }
            }
        }
    }

    /// Transactions before this are "Archived": anything older than the
    /// three calendar months the list shows (this month and the two before).
    /// It has to match those month sections exactly, or transactions between
    /// the two boundaries belong to neither and vanish from the list.
    static func archiveCutoff(now: Date, calendar: Calendar = .current) -> Date {
        let twoMonthsAgo = calendar.date(byAdding: .month, value: -2, to: now) ?? now
        return calendar.dateInterval(of: .month, for: twoMonthsAgo)?.start ?? twoMonthsAgo
    }

    /// The sections to show, newest first. With `searchText`, every
    /// matching transaction is included, archived or not.
    static func groups(for transactions: [Transaction],
                       categories: [Category],
                       accounts: [Account],
                       searchText: String,
                       showsArchived: Bool,
                       now: Date = Date(),
                       calendar: Calendar = .current) -> [Group] {
        let isSearching = !searchText.isEmpty
        let cutoff = archiveCutoff(now: now, calendar: calendar)
        let categoryNames = Dictionary(categories.map { ($0.id, $0.name.lowercased()) }, uniquingKeysWith: { a, _ in a })
        let accountNames = Dictionary(accounts.map { ($0.id, $0.name.lowercased()) }, uniquingKeysWith: { a, _ in a })
        let query = searchText.lowercased()

        let visible = transactions.filter { tx in
            if isSearching {
                return matches(tx, query: query, categoryNames: categoryNames, accountNames: accountNames)
            }
            return showsArchived || tx.date >= cutoff
        }
        .sorted { $0.date > $1.date }

        // Section boundaries.
        let startOfToday = calendar.startOfDay(for: now)
        let startOfYesterday = calendar.date(byAdding: .day, value: -1, to: startOfToday) ?? startOfToday
        let startOfThisWeek = calendar.date(byAdding: .day, value: -7, to: startOfToday) ?? startOfToday
        let startOfThisMonth = calendar.dateInterval(of: .month, for: now)?.start ?? startOfToday
        let lastMonthDate = calendar.date(byAdding: .month, value: -1, to: now) ?? now
        let lastMonth = calendar.dateInterval(of: .month, for: lastMonthDate)
        let twoMonthsAgoDate = calendar.date(byAdding: .month, value: -2, to: now) ?? now
        let twoMonthsAgo = calendar.dateInterval(of: .month, for: twoMonthsAgoDate)

        func period(of date: Date) -> Period {
            if date > now { return .future }
            if date >= startOfToday { return .today }
            if date >= startOfYesterday { return .yesterday }
            if date >= startOfThisWeek { return .thisWeek }
            if date >= startOfThisMonth { return .thisMonth }
            if let lastMonth, date >= lastMonth.start && date < lastMonth.end { return .lastMonth(lastMonthDate) }
            if let twoMonthsAgo, date >= twoMonthsAgo.start && date < twoMonthsAgo.end { return .twoMonthsAgo(twoMonthsAgoDate) }
            return .archived
        }

        // `visible` is newest first, so sections come out in display order.
        var order: [Period] = []
        var members: [Period: [Transaction]] = [:]
        for tx in visible {
            let p = period(of: tx.date)
            if members[p] == nil { order.append(p) }
            members[p, default: []].append(tx)
        }
        return order.map { Group(period: $0, transactions: members[$0] ?? []) }
    }

    /// Who, Place, Tags, the Note, category name, account name or amount
    /// contains the (lowercased) query, or the query is the amount in whole
    /// units.
    static func matches(_ tx: Transaction, query: String,
                        categoryNames: [UUID: String], accountNames: [UUID: String]) -> Bool {
        if tx.remark.lowercased().contains(query) { return true }
        if tx.who.contains(where: { $0.lowercased().contains(query) }) { return true }
        if tx.place.lowercased().contains(query) { return true }
        if tx.tags.contains(where: { $0.lowercased().contains(query) }) { return true }
        if categoryNames[tx.categoryID]?.contains(query) == true { return true }
        if accountNames[tx.accountID]?.contains(query) == true { return true }
        let amount = NSDecimalNumber(decimal: tx.amount).doubleValue
        if String(format: "%.2f", amount).contains(query) { return true }
        return String(Int(amount)) == query
    }
}
