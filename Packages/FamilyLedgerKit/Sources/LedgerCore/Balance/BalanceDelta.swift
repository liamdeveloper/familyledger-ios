/// Computes how wallet balances change when a transaction is created, edited or deleted.
///
/// The result is written as `FieldValue.increment` values in the same `WriteBatch` as the
/// transaction, so balances stay correct while offline.
public enum BalanceDelta {
    /// Income adds to the wallet, expense subtracts from it.
    public static func signedAmount(of transaction: LedgerTransaction) -> Money {
        switch transaction.kind {
        case .income: transaction.amount
        case .expense: -transaction.amount
        }
    }

    /// The increment to apply to each affected wallet.
    ///
    /// - Create: `changes(from: nil, to: new)`
    /// - Edit: `changes(from: old, to: new)`
    /// - Delete: `changes(from: old, to: nil)`
    ///
    /// Wallets whose net change is zero are omitted, so an edit that does not touch
    /// amount, kind or wallet produces an empty dictionary.
    public static func changes(
        from old: LedgerTransaction?,
        to new: LedgerTransaction?
    ) -> [Wallet.ID: Money] {
        var result: [Wallet.ID: Money] = [:]
        if let old {
            result[old.walletId, default: .zero] -= signedAmount(of: old)
        }
        if let new {
            result[new.walletId, default: .zero] += signedAmount(of: new)
        }
        return result.filter { $0.value != .zero }
    }
}
