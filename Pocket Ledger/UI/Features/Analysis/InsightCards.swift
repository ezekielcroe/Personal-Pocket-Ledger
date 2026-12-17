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
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08))
            }
            .padding(.horizontal)
    }
}

// MARK: - Breakdown Bar Row

struct BreakdownBarRow: View {
    let item: AnalyticsItem
    /// The period total, or the largest row when rows overlap (buckets).
    let scale: Decimal
    let showsPercentage: Bool
    let currencySymbol: String
    /// The bar colour: the Spent or Income colour, matching the trend.
    var barTint: Color = .accentColor

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                icon
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                    Text("\(item.count) transaction\(item.count == 1 ? "" : "s") · avg \(item.average.formattedCurrency(symbol: currencySymbol))")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                }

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
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(.secondary.opacity(0.6))
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(.secondarySystemBackground))
                        .frame(height: 6)

                    Capsule()
                        .fill(barTint)
                        .frame(width: barWidth(totalWidth: geometry.size.width), height: 6)
                }
            }
            .frame(height: 6)
        }
        .padding(.vertical, 12)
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
        case .who:       return "person"
        case .place:     return "mappin"
        case .tag:       return "number"
        case .ungrouped: return "building.columns"
        case .unmatched, .noValue: return "questionmark.circle"
        }
    }

    private var tint: Color {
        switch item.kind {
        case .category:               return .primary
        case .account:                return item.accountType?.color ?? .primary
        // Pocket Green marks only tappable things, so icons stay neutral.
        case .group, .bucket, .who, .place, .tag: return .secondary
        case .ungrouped, .unmatched, .noValue:    return .secondary
        }
    }

    private func barWidth(totalWidth: CGFloat) -> CGFloat {
        guard scale > 0 else { return 0 }
        let ratio = NSDecimalNumber(decimal: item.amount).doubleValue / NSDecimalNumber(decimal: scale).doubleValue
        return totalWidth * CGFloat(min(max(ratio, 0.0), 1.0))
    }
}
