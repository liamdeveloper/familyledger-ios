@preconcurrency import FirebaseFirestore
import LedgerCore
import os

/// `CategoryRepository` backed by `households/{householdId}/categories`.
struct FirestoreCategoryRepository: CategoryRepository, @unchecked Sendable {
    // `Firestore` is not marked `Sendable`, but Firebase documents it as thread-safe.
    private let firestore: Firestore
    private let householdID: Household.ID
    private let logger = Logger(subsystem: "FamilyLedger", category: "Categories")

    init(firestore: Firestore, householdID: Household.ID) {
        self.firestore = firestore
        self.householdID = householdID
    }

    private var collection: CollectionReference {
        firestore.householdDocument(householdID).collection(FirestorePath.categories)
    }

    func categories() -> AsyncThrowingStream<[LedgerCore.Category], any Error> {
        firestore.liveDocuments(
            matching: collection,
            logger: logger,
            decode: LedgerCore.Category.init,
            // On the device: Firestore orders by bytes, which misplaces accents and case.
            sort: { $0.sortedByName() }
        )
    }

    func add(_ category: LedgerCore.Category) throws {
        let batch = firestore.batch()
        batch.setData(category.firestoreData, forDocument: collection.document(category.id.rawValue))
        batch.commitInBackground("Adding a category", logger: logger)
    }

    func update(_ category: LedgerCore.Category) throws {
        let batch = firestore.batch()
        // `updateData`, not `setData`: an edit must never create a document.
        batch.updateData(category.editableFirestoreData, forDocument: collection.document(category.id.rawValue))
        batch.commitInBackground("Updating a category", logger: logger)
    }
}
