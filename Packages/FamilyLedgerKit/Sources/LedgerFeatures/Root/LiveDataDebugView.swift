#if DEBUG
import LedgerCore
import SwiftUI

/// Temporary, read-only view of the repository streams, to check that changes arrive live.
/// Remove it once the wallet, category and transaction screens exist (T7–T9).
/// Not localized: it is never part of a release build.
struct LiveDataDebugView: View {
    let repositories: LedgerRepositories

    @State private var wallets: [Wallet] = []
    @State private var categories: [LedgerCore.Category] = []
    @State private var transactions: [LedgerTransaction] = []
    @State private var errors: [String] = []

    private let month = MonthKey(date: .now, calendar: .ledger)

    var body: some View {
        List {
            ForEach(errors, id: \.self) { error in
                Text(verbatim: error).foregroundStyle(.red)
            }
            Section {
                ForEach(wallets) { wallet in
                    LabeledContent {
                        Text(verbatim: wallet.balance.formatted())
                    } label: {
                        Text(verbatim: wallet.name)
                    }
                }
            } header: {
                Text(verbatim: "Wallets: \(wallets.count)")
            }
            Section {
                ForEach(transactions) { transaction in
                    LabeledContent {
                        Text(verbatim: BalanceDelta.signedAmount(of: transaction).formatted())
                    } label: {
                        Text(verbatim: transaction.note.isEmpty ? "(no note)" : transaction.note)
                    }
                }
            } header: {
                Text(verbatim: "Transactions in \(month): \(transactions.count)")
            }
            Section {
                ForEach(categories) { category in
                    Label {
                        Text(verbatim: category.name)
                    } icon: {
                        Image(systemName: category.icon)
                    }
                }
            } header: {
                Text(verbatim: "Categories: \(categories.count)")
            }
        }
        .task { await observe(repositories.wallets.wallets(), "Wallets") { wallets = $0 } }
        .task { await observe(repositories.categories.categories(), "Categories") { categories = $0 } }
        .task { await observe(repositories.transactions.transactions(in: month), "Transactions") { transactions = $0 } }
    }

    private func observe<Element: Sendable>(
        _ stream: AsyncThrowingStream<Element, any Error>,
        _ name: String,
        update: (Element) -> Void
    ) async {
        do {
            for try await element in stream { update(element) }
        } catch {
            errors.append("\(name): \(error.localizedDescription)")
        }
    }
}
#endif
