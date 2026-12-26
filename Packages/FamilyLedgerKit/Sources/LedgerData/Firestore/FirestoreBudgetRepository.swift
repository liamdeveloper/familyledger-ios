@preconcurrency import FirebaseFirestore
import LedgerCore
import os

/// `BudgetRepository` backed by `households/{householdId}/budgets`.
struct FirestoreBudgetRepository: BudgetRepository, @unchecked Sendable {
    // `Firestore` is not marked `Sendable`, but Firebase documents it as thread-safe.
    private let firestore: Firestore
    private let householdID: Household.ID
    private let logger = Logger(subsystem: "FamilyLedger", category: "Budgets")

    init(firestore: Firestore, householdID: Household.ID) {
        self.firestore = firestore
        self.householdID = householdID
    }

    private var collection: CollectionReference {
        firestore.householdDocument(householdID).collection(FirestorePath.budgets)
    }

    /// The whole collection: a month can depend on a budget from years before, and there are only
    /// a few dozen documents.
    func budgets() -> AsyncThrowingStream<[Budget], any Error> {
        firestore.liveDocuments(matching: collection, logger: logger, decode: Budget.init)
    }

    func save(_ budget: Budget) throws {
        guard budget.limit.isPositive else { throw LedgerError.nonPositiveAmount }
        let batch = firestore.batch()
        // Another device may have created the document already, and this one cannot know that while
        // offline. Merge works in both cases and keeps fields that a newer app added.
        batch.setData(budget.firestoreData, forDocument: collection.document(budget.id.rawValue), merge: true)
        batch.commitInBackground("Saving a budget", logger: logger)
    }
}
