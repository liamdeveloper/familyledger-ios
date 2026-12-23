import Foundation
import LedgerCore
import Observation
import os

/// The form to add or edit a transaction.
@MainActor @Observable
final class TransactionEditorModel {
    enum Mode {
        case create
        case edit(LedgerTransaction)
    }

    enum SaveOutcome: Equatable {
        case saved
        /// The form is incomplete; Save is disabled in that state, so this is a safeguard.
        case invalid
        /// The transaction was deleted while the form was open, so there is nothing to update.
        case deleted
        /// The repository rejected the write.
        case failed
    }

    var kind: TransactionKind {
        didSet {
            guard kind != oldValue else { return }
            // A category belongs to one kind; keep the choice only if it still fits.
            if let categoryId, category(id: categoryId)?.kind != kind { self.categoryId = nil }
        }
    }
    var amountText: String
    var walletId: Wallet.ID?
    var categoryId: LedgerCore.Category.ID?
    var date: Date
    var note: String

    @ObservationIgnored let mode: Mode
    @ObservationIgnored private let wallets: [Wallet]
    @ObservationIgnored private let categories: [LedgerCore.Category]
    @ObservationIgnored private let repository: any TransactionRepository
    @ObservationIgnored private let userID: UserID
    @ObservationIgnored private let latestVersion: @MainActor (LedgerTransaction.ID) -> LedgerTransaction?
    @ObservationIgnored private let didSave: @MainActor (_ new: LedgerTransaction, _ old: LedgerTransaction?) -> Void
    /// Saving again, for example with a quick second tap while the form closes, would add the
    /// transaction or its balance change twice.
    @ObservationIgnored private var hasSaved = false
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "TransactionEditor")

    /// - Parameters:
    ///   - wallets: All wallets, archived included, so an old transaction can show its wallet.
    ///   - categories: All categories, archived included.
    ///   - latestVersion: Looks up the stored version when saving an edit.
    ///   - didSave: Called once after a save, with the version it replaced, or `nil` if it is new.
    init(
        mode: Mode,
        wallets: [Wallet],
        categories: [LedgerCore.Category],
        repository: any TransactionRepository,
        userID: UserID,
        latestVersion: @escaping @MainActor (LedgerTransaction.ID) -> LedgerTransaction?,
        didSave: @escaping @MainActor (_ new: LedgerTransaction, _ old: LedgerTransaction?) -> Void = { _, _ in },
        now: Date = .now
    ) {
        self.mode = mode
        self.wallets = wallets
        self.categories = categories
        self.repository = repository
        self.userID = userID
        self.latestVersion = latestVersion
        self.didSave = didSave
        switch mode {
        case .create:
            kind = .expense
            amountText = ""
            // Most people have one main wallet; the category is left for the user to choose.
            walletId = wallets.first { !$0.isArchived }?.id
            categoryId = nil
            date = now
            note = ""
        case .edit(let transaction):
            kind = transaction.kind
            amountText = MoneyInput.editingText(for: transaction.amount)
            walletId = transaction.walletId
            categoryId = transaction.categoryId
            date = transaction.date
            note = transaction.note
        }
    }

    var isNew: Bool {
        if case .create = mode { true } else { false }
    }

    var amount: Money? {
        guard let amount = MoneyInput.parse(amountText, allowsNegative: false), amount.isPositive else { return nil }
        return amount
    }

    /// Active wallets, plus the transaction's own wallet if it was archived since.
    var availableWallets: [Wallet] {
        wallets.filter { !$0.isArchived || $0.id == originalWalletId }
    }

    /// Visible categories of the selected kind, plus the transaction's own category if hidden.
    var categoryGroups: [CategoryTree.Group] {
        CategoryTree(categories).visibleGroups(of: kind, keeping: originalCategoryId)
    }

    var availableCategories: [LedgerCore.Category] { categoryGroups.flatMap(\.all) }

    var selectedCategory: LedgerCore.Category? { categoryId.flatMap(category(id:)) }

    var selectedParent: LedgerCore.Category? {
        selectedCategory.flatMap { CategoryTree(categories).parent(of: $0) }
    }

    var selectedWallet: Wallet? { wallets.first { $0.id == walletId } }

    var canSave: Bool {
        amount != nil
            && walletId.map { id in availableWallets.contains { $0.id == id } } == true
            && categoryId.map { id in availableCategories.contains { $0.id == id } } == true
    }

    func category(id: LedgerCore.Category.ID) -> LedgerCore.Category? { categories.first { $0.id == id } }

    /// Saves to the local cache without waiting for the server. Once saved, further calls do nothing.
    func save() -> SaveOutcome {
        guard !hasSaved else { return .saved }
        guard canSave, let amount, let walletId, let categoryId else { return .invalid }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            switch mode {
            case .create:
                let new = LedgerTransaction(
                    amount: amount,
                    kind: kind,
                    walletId: walletId,
                    categoryId: categoryId,
                    date: date,
                    note: trimmedNote,
                    createdBy: userID
                )
                try repository.add(new)
                hasSaved = true
                didSave(new, nil)
            case .edit(let opened):
                // The balance change is computed against what is stored now, not against the
                // copy taken when the form opened: the transaction may have changed since.
                guard let stored = latestVersion(opened.id) else { return .deleted }
                var updated = stored
                updated.amount = amount
                updated.kind = kind
                updated.walletId = walletId
                updated.categoryId = categoryId
                updated.date = date
                updated.note = trimmedNote
                updated.updatedAt = .now
                try repository.update(updated, replacing: stored)
                hasSaved = true
                didSave(updated, stored)
            }
            return .saved
        } catch {
            logger.error("Saving transaction failed: \(error.localizedDescription, privacy: .public)")
            return .failed
        }
    }

    private var originalWalletId: Wallet.ID? {
        if case .edit(let transaction) = mode { transaction.walletId } else { nil }
    }

    private var originalCategoryId: LedgerCore.Category.ID? {
        if case .edit(let transaction) = mode { transaction.categoryId } else { nil }
    }
}
