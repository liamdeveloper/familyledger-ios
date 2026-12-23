import Foundation
@preconcurrency import FirebaseFirestore
import LedgerCore
import os

/// `HouseholdRepository` backed by Firestore.
///
/// `users/{uid}` stores which household a user belongs to. A new household, its link and its
/// default wallet and categories are written in one `WriteBatch`, which applies to the local cache at once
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
        let field = FirestorePath.UserField.householdId
        guard let rawValue = snapshot.get(field) as? String else {
            throw LedgerDataError.invalidDocument(path: snapshot.reference.path, field: field)
        }
        return Household.ID(rawValue: rawValue)
    }

    func create(_ household: Household, wallets: [Wallet], categories: [LedgerCore.Category]) throws {
        let householdRef = firestore.householdDocument(household.id)
        let batch = firestore.batch()
        batch.setData(household.firestoreData, forDocument: householdRef)
        batch.setData(
            [
                FirestorePath.UserField.householdId: household.id.rawValue,
                FirestorePath.UserField.createdAt: household.createdAt,
            ],
            forDocument: userDocument(household.ownerId)
        )
        for wallet in wallets {
            let ref = householdRef.collection(FirestorePath.wallets).document(wallet.id.rawValue)
            batch.setData(wallet.firestoreData, forDocument: ref)
        }
        for category in categories {
            let ref = householdRef.collection(FirestorePath.categories).document(category.id.rawValue)
            batch.setData(category.firestoreData, forDocument: ref)
        }
        batch.commitInBackground("Creating a household", logger: logger)
    }

    private func userDocument(_ user: UserID) -> DocumentReference {
        firestore.collection(FirestorePath.users).document(user.rawValue)
    }
}
