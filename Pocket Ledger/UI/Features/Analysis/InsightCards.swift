//
//  InsightCards.swift
//  Pocket Ledger
//
//  Building blocks of the Insights cards.
//

import SwiftUI

// MARK: - Card Style

extension View {
    func insightCard() -> some View {
        self
            .padding()
            .background(Color(UIColor.systemBackground))
            .cornerRadius(16)
            .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)
            .padding(.horizontal)
    }
}

// MARK: - Allocation Bar

/// Where the period's money went, as one bar: spent, saved, debt paid, and
/// what's left. Scaled to income, or to total outgoings if those exceed it.
struct AllocationBar: View {
    let flows: PillarFlows

    private var segments: [(Decimal, Color)] {
        [
            (flows.spent, .red),
            (max(flows.savedNet, 0), .blue),
            (flows.debtPaid, .orange),
            (max(flows.leftOver, 0), .green),
        ].filter { $0.0 > 0 }
    }

    var body: some View {
        GeometryReader { geometry in
            let total = segments.reduce(Decimal(0)) { $0 + $1.0 }
            HStack(spacing: 2) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    let ratio = total > 0
                        ? NSDecimalNumber(decimal: segment.0).doubleValue / NSDecimalNumber(decimal: total).doubleValue
                        : 0
                    RoundedRectangle(cornerRadius: 3)
                        .fill(segment.1)
                        .frame(width: max(0, geometry.size.width * ratio - 2))
                }
            }
        }
    }
}

// MARK: - Breakdown Bar Row

struct BreakdownBarRow: View {
    let item: AnalyticsItem
    /// The period total, or the largest row when rows overlap (buckets).
    let scale: Decimal
    let showsPercentage: Bool
    let currencySymbol: String

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                icon
                    .frame(width: 22)

                Text(item.name)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(.primary)

                Spacer()

                VStack(alignment: .trailing, spacing: 0) {
                    Text(item.amount.formattedCurrency(symbol: currencySymbol))
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundColor(.primary)

                    if showsPercentage && scale > 0 {
                        // Decimal division yields 38-digit mantissas that
                        // overflow NSDecimalNumber.intValue (it returns 0),
                        // so convert through Double instead.
                        let pct = NSDecimalNumber(decimal: item.amount).doubleValue
                                / NSDecimalNumber(decimal: scale).doubleValue * 100
                        Text("\(Int(pct.rounded()))%")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }

                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundColor(.secondary.opacity(0.6))
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(.secondarySystemBackground))
                        .frame(height: 6)

                    Capsule()
                        .fill(tint)
                        .frame(width: barWidth(totalWidth: geometry.size.width), height: 6)
                }
            }
            .frame(height: 6)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var icon: some View {
        if item.kind == .category, !item.emoji.isEmpty {
            Text(item.emoji)
        } else {
            Image(systemName: systemImage)
                .foregroundColor(tint)
        }
    }

    private var systemImage: String {
        switch item.kind {
        case .category:  return "tag"
        case .account:   return item.accountType?.icon ?? "building.columns"
        case .group:     return "folder.fill"
        case .bucket:    return "text.magnifyingglass"
        case .ungrouped: return "building.columns"
        case .unmatched: return "questionmark.circle"
        }
    }

    private var tint: Color {
        switch item.kind {
        case .category:               return .primary
        case .account:                return item.accountType?.color ?? .primary
        case .group:                  return .purple
        case .bucket:                 return .teal
        case .ungrouped, .unmatched:  return .secondary
        }
    }

    private func barWidth(totalWidth: CGFloat) -> CGFloat {
        guard scale > 0 else { return 0 }
        let ratio = NSDecimalNumber(decimal: item.amount).doubleValue / NSDecimalNumber(decimal: scale).doubleValue
        return totalWidth * CGFloat(min(max(ratio, 0.0), 1.0))
    }
}
