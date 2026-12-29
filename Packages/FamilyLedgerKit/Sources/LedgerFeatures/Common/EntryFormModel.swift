import Foundation
import LedgerCore
import Observation

/// What the forms for a transaction and for a recurring rule have in common: an amount, a wallet, a
/// category and a note. `EntryForm` shows it.
@MainActor
protocol EntryFormModel: AnyObject, Observable {
    /// Set it with `dropCategoryOfOtherKind()` in `didSet`.
    var kind: TransactionKind { get set }
    var amountText: String { get set }
    var walletId: Wallet.ID? { get set }
    var categoryId: LedgerCore.Category.ID? { get set }
    var note: String { get set }

    var isNew: Bool { get }
    /// All of them, hidden ones included, so an old entry can show its own.
    var wallets: [Wallet] { get }
    var categories: [LedgerCore.Category] { get }
    /// What the entry being edited had when the form opened, `nil` for a new one.
    var originalWalletId: Wallet.ID? { get }
    var originalCategoryId: LedgerCore.Category.ID? { get }
}

extension EntryFormModel {
    var amount: Money? {
        guard let amount = MoneyInput.parse(amountText, allowsNegative: false), amount.isPositive else { return nil }
        return amount
    }

    var trimmedNote: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Active wallets, plus the entry's own wallet if it was archived since.
    var availableWallets: [Wallet] {
        wallets.filter { !$0.isArchived || $0.id == originalWalletId }
    }

    /// Visible categories of the selected kind, plus the entry's own category if hidden.
    var categoryGroups: [CategoryTree.Group] {
        CategoryTree(categories).visibleGroups(of: kind, keeping: originalCategoryId)
    }

    var availableCategories: [LedgerCore.Category] { categoryGroups.flatMap(\.all) }

    var selectedCategory: LedgerCore.Category? { categoryId.flatMap(category(id:)) }

    var selectedParent: LedgerCore.Category? {
        selectedCategory.flatMap { CategoryTree(categories).parent(of: $0) }
    }

    var selectedWallet: Wallet? { wallets.first { $0.id == walletId } }

    /// The amount is valid, and the wallet and the category can be chosen.
    var isEntryComplete: Bool {
        amount != nil
            && walletId.map { id in availableWallets.contains { $0.id == id } } == true
            && categoryId.map { id in availableCategories.contains { $0.id == id } } == true
    }

    func category(id: LedgerCore.Category.ID) -> LedgerCore.Category? { categories.first { $0.id == id } }

    /// A category belongs to one kind; keep the choice only if it still fits.
    func dropCategoryOfOtherKind() {
        if let categoryId, category(id: categoryId)?.kind != kind { self.categoryId = nil }
    }
}
