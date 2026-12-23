import Foundation
@preconcurrency import FirebaseFirestore
import LedgerCore
import os

/// `TransactionRepository` backed by `households/{householdId}/transactions`.
///
/// Every write is one `WriteBatch` holding the transaction and the wallet increments, so a
/// balance can never sync without its transaction.
struct FirestoreTransactionRepository: TransactionRepository, @unchecked Sendable {
    // `Firestore` is not marked `Sendable`, but Firebase documents it as thread-safe.
    private let firestore: Firestore
    private let householdID: Household.ID
    private let calendar: Calendar
    private let logger = Logger(subsystem: "FamilyLedger", category: "Transactions")

    init(firestore: Firestore, householdID: Household.ID, calendar: Calendar = .ledger) {
        self.firestore = firestore
        self.householdID = householdID
        self.calendar = calendar
    }

    private var collection: CollectionReference {
        firestore.householdDocument(householdID).collection(FirestorePath.transactions)
    }

    func transactions(in month: MonthKey) -> AsyncThrowingStream<[LedgerTransaction], any Error> {
        typealias Field = FirestorePath.TransactionField
        // Needs the composite index in `firebase/firestore.indexes.json`.
        return firestore.liveDocuments(
            matching: collection
                .whereField(Field.monthKey, isEqualTo: month.rawValue)
                .order(by: Field.date, descending: true),
            logger: logger,
            decode: LedgerTransaction.init,
            // Firestore orders equal dates by document ID, which is random.
            sort: { $0.sortedNewestFirst() }
        )
    }

    func add(_ transaction: LedgerTransaction) throws {
        guard transaction.amount.isPositive else { throw LedgerError.nonPositiveAmount }
        let batch = firestore.batch()
        batch.setData(transaction.firestoreData(calendar: calendar), forDocument: document(transaction.id))
        addBalanceChanges(from: nil, to: transaction, to: batch)
        batch.commitInBackground("Adding a transaction", logger: logger)
    }

    func update(_ transaction: LedgerTransaction, replacing old: LedgerTransaction) throws {
        guard transaction.amount.isPositive else { throw LedgerError.nonPositiveAmount }
        let batch = firestore.batch()
        batch.updateData(
            transaction.updateFirestoreData(replacing: old, calendar: calendar),
            forDocument: document(transaction.id)
        )
        addBalanceChanges(from: old, to: transaction, to: batch)
        batch.commitInBackground("Updating a transaction", logger: logger)
    }

    func delete(_ transaction: LedgerTransaction) throws {
        let batch = firestore.batch()
        batch.deleteDocument(document(transaction.id))
        addBalanceChanges(from: transaction, to: nil, to: batch)
        batch.commitInBackground("Deleting a transaction", logger: logger)
    }

    private func document(_ id: LedgerTransaction.ID) -> DocumentReference {
        collection.document(id.rawValue)
    }

    private func addBalanceChanges(from old: LedgerTransaction?, to new: LedgerTransaction?, to batch: WriteBatch) {
        let wallets = firestore.householdDocument(householdID).collection(FirestorePath.wallets)
        for (walletID, change) in BalanceDelta.changes(from: old, to: new) {
            batch.updateData(
                [FirestorePath.WalletField.transactionsTotal: FieldValue.increment(change.minorUnits)],
                forDocument: wallets.document(walletID.rawValue)
            )
        }
    }
}
