@preconcurrency import FirebaseFirestore
import LedgerCore
import os

/// `WalletRepository` backed by `households/{householdId}/wallets`.
struct FirestoreWalletRepository: WalletRepository, @unchecked Sendable {
    // `Firestore` is not marked `Sendable`, but Firebase documents it as thread-safe.
    private let firestore: Firestore
    private let householdID: Household.ID
    private let logger = Logger(subsystem: "FamilyLedger", category: "Wallets")

    init(firestore: Firestore, householdID: Household.ID) {
        self.firestore = firestore
        self.householdID = householdID
    }

    private var collection: CollectionReference {
        firestore.householdDocument(householdID).collection(FirestorePath.wallets)
    }

    func wallets() -> AsyncThrowingStream<[Wallet], any Error> {
        firestore.liveDocuments(
            matching: collection.order(by: FirestorePath.WalletField.createdAt),
            logger: logger,
            decode: Wallet.init
        )
    }

    func add(_ wallet: Wallet) throws {
        let batch = firestore.batch()
        batch.setData(wallet.firestoreData, forDocument: collection.document(wallet.id.rawValue))
        batch.commitInBackground("Adding a wallet", logger: logger)
    }

    func update(_ wallet: Wallet) throws {
        let batch = firestore.batch()
        batch.updateData(wallet.editableFirestoreData, forDocument: collection.document(wallet.id.rawValue))
        batch.commitInBackground("Updating a wallet", logger: logger)
    }
}
