import Foundation
@preconcurrency import FirebaseFirestore
import LedgerCore
import os

/// `RecurringRuleRepository` backed by `households/{householdId}/recurringRules`.
struct FirestoreRecurringRuleRepository: RecurringRuleRepository, @unchecked Sendable {
    // `Firestore` is not marked `Sendable`, but Firebase documents it as thread-safe.
    private let firestore: Firestore
    private let householdID: Household.ID
    private let calendar: Calendar
    private let logger = Logger(subsystem: "FamilyLedger", category: "RecurringRules")

    init(firestore: Firestore, householdID: Household.ID, calendar: Calendar = .ledger) {
        self.firestore = firestore
        self.householdID = householdID
        self.calendar = calendar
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

    /// If another device was faster, the server rejects the batch, and with it the balance change.
    func record(_ day: DayKey, of rule: RecurringRule, createdBy user: UserID, at date: Date) throws {
        guard rule.amount.isPositive else { throw LedgerError.nonPositiveAmount }
        let transaction = rule.transaction(on: day, createdBy: user, at: date, calendar: calendar)
        let household = firestore.householdDocument(householdID)
        let batch = firestore.batch()
        batch.setData(
            transaction.firestoreData(calendar: calendar),
            forDocument: household.collection(FirestorePath.transactions).document(transaction.id.rawValue)
        )
        batch.addBalanceChanges(from: nil, to: transaction, wallets: household.collection(FirestorePath.wallets))
        batch.updateData(RecurringRule.recordFirestoreData(day), forDocument: collection.document(rule.id.rawValue))
        batch.commitInBackground("Recording \(day) of a recurring rule", logger: logger)
    }
}
