/// Collection names and document fields shared by the Firestore repositories.
/// Field names are part of the stored data: renaming a Swift property must not rename them.
enum FirestorePath {
    static let users = "users"
    static let households = "households"
    static let categories = "categories"

    enum UserField {
        static let householdId = "householdId"
        static let createdAt = "createdAt"
    }
}
