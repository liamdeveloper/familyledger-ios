import Foundation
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

    func update(_ rule: RecurringRule, replacing old: RecurringRule) throws {
        guard rule.amount.isPositive else { throw LedgerError.nonPositiveAmount }
        let batch = firestore.batch()
        batch.updateData(rule.updateFirestoreData(replacing: old), forDocument: collection.document(rule.id.rawValue))
        batch.commitInBackground("Updating a recurring rule", logger: logger)
    }

    func stop(_ id: RecurringRule.ID, at date: Date) throws {
        let batch = firestore.batch()
        batch.updateData(RecurringRule.stopFirestoreData(at: date), forDocument: collection.document(id.rawValue))
        batch.commitInBackground("Stopping a recurring rule", logger: logger)
    }
}
