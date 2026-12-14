@preconcurrency import FirebaseAuth
import LedgerCore

/// `AuthService` backed by Firebase Auth. The signed-in user is kept in the keychain,
/// so `currentUserID` is available offline on later launches.
struct FirebaseAuthService: AuthService {
    var currentUserID: UserID? {
        Auth.auth().currentUser.map { UserID(rawValue: $0.uid) }
    }

    func signInAnonymously() async throws -> UserID {
        let result = try await Auth.auth().signInAnonymously()
        return UserID(rawValue: result.user.uid)
    }
}
