import Foundation
@preconcurrency import FirebaseCore
@preconcurrency import FirebaseFirestore
import LedgerCore

/// Entry point the app target uses to set up Firebase.
public enum LedgerFirebase {
    /// Configures Firebase and returns the app's dependencies backed by it, or `nil` when
    /// `GoogleService-Info.plist` is not in the app bundle (it is never committed).
    ///
    /// Call exactly once at launch (Firebase raises on a second `configure`).
    /// The app must not call this when running tests.
    @MainActor
    public static func configure() -> AppDependencies? {
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return nil }
        FirebaseApp.configure()
        let firestore = makeFirestore()
        return AppDependencies(
            bootstrapper: SessionBootstrapper(
                auth: FirebaseAuthService(),
                households: FirestoreHouseholdRepository(firestore: firestore)
            ),
            makeRepositories: { session in
                LedgerRepositories(
                    wallets: FirestoreWalletRepository(firestore: firestore, householdID: session.householdID),
                    categories: FirestoreCategoryRepository(firestore: firestore, householdID: session.householdID),
                    transactions: FirestoreTransactionRepository(firestore: firestore, householdID: session.householdID),
                    budgets: FirestoreBudgetRepository(firestore: firestore, householdID: session.householdID),
                    recurringRules: FirestoreRecurringRuleRepository(firestore: firestore, householdID: session.householdID)
                )
            },
            networkControl: FirestoreNetworkControl(firestore: firestore)
        )
    }

    /// Settings must be applied before any other Firestore call.
    private static func makeFirestore() -> Firestore {
        let settings = FirestoreSettings()
        // Persistent cache is what lets writes and reads work offline. It is the iOS default,
        // set explicitly here because the app depends on it.
        settings.cacheSettings = PersistentCacheSettings(sizeBytes: NSNumber(value: 100 * 1024 * 1024))
        let firestore = Firestore.firestore()
        firestore.settings = settings
        return firestore
    }
}
