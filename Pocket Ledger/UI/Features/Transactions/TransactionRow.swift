import SwiftUI

/// Transaction row, up to three lines beside the category emoji:
/// 1. Who, else the Note, else the category; the amount on the right.
/// 2. Category (when line 1 isn't already it) and account.
/// 3. Place, the Note (when line 1 is Who), tags, and the one-off flag.
/// Line 3 appears only when there's something to put on it.
struct TransactionRow: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @EnvironmentObject var accountStore: AccountStore
    @AppStorage("currencySymbol") private var currencySymbol: String = "$"
    var transaction: Transaction

    var body: some View {
        HStack(spacing: 12) {
            Text(categoryEmoji)
                .font(.title2)
                .frame(width: 40, height: 40)
                .background(Color(.secondarySystemBackground))
                .clipShape(Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                primaryLine
                    .font(.body)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                HStack(spacing: 4) {
                    if showsCategoryOnSecondLine {
                        Text(categoryName)
                        Text("·")
                    }
                    if let account {
                        AccountTypeIcon(type: account.accountType, size: 14)
                        Text(account.name)
                    }
                    if transaction.linkedTransactionID != nil {
                        Image(systemName: "link")
                            .font(.caption)
                            .accessibilityLabel("Transfer")
                    }
                }
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)

                if hasThirdLine {
                    thirdLine
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()
            
            // Direction arrow, sign and colour all say in or out, so the
            // meaning never rests on colour alone.
            HStack(spacing: 4) {
                if let arrow = direction.arrow {
                    Image(systemName: arrow)
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                Text("\(transaction.type == .inflow ? "+" : "−")\(transaction.amount.formattedCurrency(symbol: currencySymbol))")
                    .font(.rowAmount)
                    .lineLimit(1)
            }
            .foregroundStyle(direction.color)
            .layoutPriority(1)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(direction.label), \(transaction.amount.formattedCurrency(symbol: currencySymbol))")
        }
        .padding(.vertical, 4)
    }

    // MARK: - Helpers
    
    private var account: Account? {
        accountStore.accounts.first(where: { $0.id == transaction.accountID })
    }
    
    private var category: Category? {
        transactionStore.categories.first(where: { $0.id == transaction.categoryID })
    }

    private var categoryName: String {
        category?.name ?? "Uncategorized"
    }
    
    private var categoryEmoji: String {
        category?.emoji ?? "📝"
    }
    
    private var direction: MoneyDirection { MoneyDirection(transaction) }

    // MARK: - Lines

    @ViewBuilder
    private var primaryLine: some View {
        if !transaction.who.isEmpty {
            Text(DetailFields.text(of: transaction.who))
        } else if !transaction.remark.isEmpty {
            RemarkText.styled(transaction.remark)
        } else {
            Text(categoryName)
        }
    }

    /// The category goes on line 2 unless line 1 is already showing it.
    private var showsCategoryOnSecondLine: Bool {
        !transaction.who.isEmpty || !transaction.remark.isEmpty
    }

    /// The Note, when line 1 shows Who instead.
    private var secondaryNote: String? {
        guard !transaction.who.isEmpty, !transaction.remark.isEmpty else { return nil }
        return transaction.remark
    }

    private var hasThirdLine: Bool {
        !transaction.place.isEmpty || secondaryNote != nil || !transaction.tags.isEmpty || transaction.isOutlier
    }

    /// A small icon tight against its text (a Label leaves a wide gap at
    /// caption size).
    private func iconAndText(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol)
                .font(.caption2)
                .accessibilityHidden(true)
            Text(text)
        }
    }

    private var thirdLine: some View {
        HStack(spacing: 6) {
            if transaction.isOutlier {
                iconAndText("flag", "One-off")
            }
            if !transaction.place.isEmpty {
                iconAndText("mappin", transaction.place)
                    .accessibilityLabel("Place: \(transaction.place)")
            }
            if let note = secondaryNote {
                Text(note)
            }
            if !transaction.tags.isEmpty {
                Text(transaction.tags.map { "#\($0)" }.joined(separator: " "))
                    .accessibilityLabel("Tags: \(transaction.tags.joined(separator: ", "))")
            }
        }
    }
}

// MARK: - Money Direction

/// Which way a transaction moves money, and how that's shown everywhere:
/// green for money in, orange for money out, and grey for a transfer,
/// which only moves money between your own accounts.
enum MoneyDirection {
    case moneyIn, moneyOut, transfer

    /// A transfer is identified by its link to a partner leg, not by name.
    init(_ transaction: Transaction) {
        if transaction.linkedTransactionID != nil {
            self = .transfer
        } else {
            self = transaction.type == .inflow ? .moneyIn : .moneyOut
        }
    }

    init(_ type: TransactionType) {
        switch type {
        case .inflow:   self = .moneyIn
        case .outflow:  self = .moneyOut
        case .transfer: self = .transfer
        }
    }

    var color: Color {
        switch self {
        case .moneyIn:  return .moneyIn
        case .moneyOut: return .moneyOut
        case .transfer: return .secondary
        }
    }

    /// A second cue beside the colour. Transfers already carry their own
    /// icon in the row, so they don't get one here.
    var arrow: String? {
        switch self {
        case .moneyIn:  return "arrow.down.left"
        case .moneyOut: return "arrow.up.right"
        case .transfer: return nil
        }
    }

    var label: String {
        switch self {
        case .moneyIn:  return "Money in"
        case .moneyOut: return "Money out"
        case .transfer: return "Transfer"
        }
    }
}

// MARK: - Remark Text

/// A remark with its #tags shown in the accent colour, so the "why" stands
/// out from the "who" ("Dinner at Lolla #datenight").
enum RemarkText {
    static func styled(_ remark: String) -> Text {
        RemarkMatcher.segments(of: remark).reduce(Text(verbatim: "")) { text, segment in
            let part = segment.isTag
                ? Text(verbatim: segment.text).foregroundColor(.accentColor).fontWeight(.medium)
                : Text(verbatim: segment.text)
            return Text("\(text)\(part)")
        }
    }
}
