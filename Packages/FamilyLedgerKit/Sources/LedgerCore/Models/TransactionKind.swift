/// Whether money comes in or goes out. Used by both transactions and categories.
public enum TransactionKind: String, Hashable, Sendable, Codable, CaseIterable {
    case income
    case expense
}
