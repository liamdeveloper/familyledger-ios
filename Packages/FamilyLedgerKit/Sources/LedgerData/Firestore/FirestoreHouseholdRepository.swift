import Foundation
@preconcurrency import FirebaseFirestore
import LedgerCore
import os

/// `HouseholdRepository` backed by Firestore.
///
/// `users/{uid}` stores which household a user belongs to. A new household, its link and its
/// default categories are written in one `WriteBatch`, which applies to the local cache at once
/// and syncs when the device is online.
struct FirestoreHouseholdRepository: HouseholdRepository, @unchecked Sendable {
    // `Firestore` is not marked `Sendable`, but Firebase documents it as thread-safe.
    private let firestore: Firestore
    private let logger = Logger(subsystem: "FamilyLedger", category: "Household")

    init(firestore: Firestore) {
        self.firestore = firestore
    }

    func householdID(for user: UserID) async throws -> Household.ID? {
        let snapshot = try await userDocument(user).getDocument()
        guard snapshot.exists else {
            // The cache can also remember that a document is missing. Only the server can
            // confirm that the user has no household; otherwise a second one could be created.
            guard !snapshot.metadata.isFromCache else { throw LedgerDataError.unconfirmedHousehold }
            return nil
        }
        guard let rawValue = snapshot.get(FirestorePath.UserField.householdId) as? String else {
            throw LedgerDataError.invalidDocument(path: snapshot.reference.path)
        }
        return Household.ID(rawValue: rawValue)
    }

    func create(_ household: Household, categories: [LedgerCore.Category]) throws {
        let householdRef = firestore.collection(FirestorePath.households).document(household.id.rawValue)
        let batch = firestore.batch()
        batch.setData(household.firestoreData, forDocument: householdRef)
        batch.setData(
            [
                FirestorePath.UserField.householdId: household.id.rawValue,
                FirestorePath.UserField.createdAt: household.createdAt,
            ],
            forDocument: userDocument(household.ownerId)
        )
        for category in categories {
            let ref = householdRef.collection(FirestorePath.categories).document(category.id.rawValue)
            batch.setData(category.firestoreData, forDocument: ref)
        }
        // Not awaited: the completion only runs once the server confirms, which may be much later.
        let logger = logger
        batch.commit { error in
            if let error {
                logger.error("Creating household failed on the server: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func userDocument(_ user: UserID) -> DocumentReference {
        firestore.collection(FirestorePath.users).document(user.rawValue)
    }
}
