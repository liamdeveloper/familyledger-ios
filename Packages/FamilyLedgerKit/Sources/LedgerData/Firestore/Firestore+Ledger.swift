import Foundation
@preconcurrency import FirebaseFirestore
import LedgerCore
import os

extension Firestore {
    func householdDocument(_ id: Household.ID) -> DocumentReference {
        collection(FirestorePath.households).document(id.rawValue)
    }

    /// Emits the decoded results of `query` now and after every change, local or remote.
    ///
    /// On the first launch the listener can reach the server before the batch that creates the
    /// household does. The rules then deny it, and Firestore never restarts a denied listener.
    /// So after a denial this waits for pending writes and subscribes once more. While offline no
    /// denial arrives, and the listener keeps serving the local cache.
    ///
    /// `sort` is for orders that Firestore cannot produce itself.
    ///
    /// A document that cannot be decoded is logged and left out, so one bad document does not
    /// hide all the others.
    func liveDocuments<Model: Sendable>(
        matching query: Query,
        logger: Logger,
        decode: @escaping @Sendable (FirestoreDocument) throws -> Model,
        sort: @escaping @Sendable ([Model]) -> [Model] = { $0 }
    ) -> AsyncThrowingStream<[Model], any Error> {
        resubscribingStream {
            AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
                let registration = query.addSnapshotListener { snapshot, error in
                    guard let snapshot else {
                        continuation.finish(throwing: error)
                        return
                    }
                    let models = snapshot.documents.compactMap { document -> Model? in
                        do {
                            return try decode(FirestoreDocument(document))
                        } catch {
                            logger.error("Skipped a document: \(String(describing: error), privacy: .public)")
                            return nil
                        }
                    }
                    continuation.yield(sort(models))
                }
                continuation.onTermination = { _ in registration.remove() }
            }
        } recover: { error in
            guard Self.isPermissionDenied(error) else { return false }
            logger.notice("Listener denied; subscribing again after pending writes")
            try await self.waitForPendingWrites()
            return true
        }
    }

    private static func isPermissionDenied(_ error: any Error) -> Bool {
        let error = error as NSError
        return error.domain == FirestoreErrorDomain
            && error.code == FirestoreErrorCode.permissionDenied.rawValue
    }
}

extension WriteBatch {
    /// Moves the balances along with a transaction written in the same batch.
    func addBalanceChanges(from old: LedgerTransaction?, to new: LedgerTransaction?, wallets: CollectionReference) {
        for (walletID, change) in BalanceDelta.changes(from: old, to: new) {
            updateData(
                [FirestorePath.WalletField.transactionsTotal: FieldValue.increment(change.minorUnits)],
                forDocument: wallets.document(walletID.rawValue)
            )
        }
    }

    /// Applies the batch to the local cache at once and lets it sync in the background.
    ///
    /// Not awaited: the completion only runs once the server answers, which may be much later.
    /// If the server rejects the batch, Firestore rolls the local change back and listeners emit
    /// the old data again.
    func commitInBackground(_ operation: String, logger: Logger) {
        commit { error in
            if let error {
                logger.error("\(operation, privacy: .public) failed on the server: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
