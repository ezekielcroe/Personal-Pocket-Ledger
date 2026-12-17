import SwiftUI

/// Transaction row: emoji | Who (or the Note), then account and Place | amount
struct TransactionRow: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @EnvironmentObject var accountStore: AccountStore
    @AppStorage("currencySymbol") private var currencySymbol: String = "$"
    var transaction: Transaction

    var body: some View {
        HStack(spacing: 12) {
            // VISUAL: Category Emoji (larger, prominent)
            Text(categoryEmoji)
                .font(.title2)
                .frame(width: 40, height: 40)
                .background(Color(.secondarySystemBackground))
                .clipShape(Circle())
            
            VStack(alignment: .leading, spacing: 4) {
                // Primary: Who, else the Note, else the account or category.
                if !transaction.who.isEmpty {
                    Text(DetailFields.text(of: transaction.who))
                        .font(.body)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else if !transaction.remark.isEmpty {
                    RemarkText.styled(transaction.remark)
                        .font(.body)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else if let accName = accountName {
                    Text(accName)
                        .font(.body)
                        .foregroundColor(.primary)
                } else {
                    Text(categoryName)
                        .font(.body)
                        .foregroundColor(.primary)
                }
                
                // Secondary: Account Type Icon + Account Name + Link Indicator
                HStack(spacing: 4) {
                    if let account = account {
                        AccountTypeIcon(type: account.accountType, size: 14)
                        Text(account.name)
                    }
                    if !transaction.place.isEmpty {
                        Text("· \(transaction.place)")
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
    
    private var accountName: String? {
        account?.name
    }
    
    private var direction: MoneyDirection { MoneyDirection(transaction) }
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
