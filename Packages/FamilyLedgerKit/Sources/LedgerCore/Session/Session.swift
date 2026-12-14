/// The signed-in user and the household whose data the app shows.
public struct Session: Hashable, Sendable {
    public let userID: UserID
    public let householdID: Household.ID

    public init(userID: UserID, householdID: Household.ID) {
        self.userID = userID
        self.householdID = householdID
    }
}
