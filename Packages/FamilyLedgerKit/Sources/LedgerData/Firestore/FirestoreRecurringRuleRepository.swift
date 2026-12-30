@preconcurrency import FirebaseFirestore
import LedgerCore
import os

/// `RecurringRuleRepository` backed by `households/{householdId}/recurringRules`.
struct FirestoreRecurringRuleRepository: RecurringRuleRepository, @unchecked Sendable {
    // `Firestore` is not marked `Sendable`, but Firebase documents it as thread-safe.
    private let firestore: Firestore
    private let householdID: Household.ID
    private let logger = Logger(subsystem: "FamilyLedger", category: "RecurringRules")

    init(firestore: Firestore, householdID: Household.ID) {
        self.firestore = firestore
        self.householdID = householdID
    }

    private var collection: CollectionReference {
        firestore.householdDocument(householdID).collection(FirestorePath.recurringRules)
    }

    func rules() -> AsyncThrowingStream<[RecurringRule], any Error> {
        firestore.liveDocuments(matching: collection, logger: logger, decode: RecurringRule.init)
    }

    func add(_ rule: RecurringRule) throws {
        guard rule.amount.isPositive else { throw LedgerError.nonPositiveAmount }
        let batch = firestore.batch()
        batch.setData(rule.firestoreData, forDocument: collection.document(rule.id.rawValue))
        batch.commitInBackground("Adding a recurring rule", logger: logger)
    }
}
