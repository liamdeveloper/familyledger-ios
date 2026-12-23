import LedgerCore
import Testing

struct IconCodeTests {
    /// These strings are in Firestore and shared with other apps. Adding one is fine; if this fails
    /// because one changed or went away, stored wallets and categories lose their icon.
    @Test func storedCodesNeverChange() {
        #expect(IconCode.allCases.map(\.rawValue) == [
            "food", "coffee", "cart", "bag", "car", "fuel", "bus", "airplane",
            "house", "electricity", "water", "wifi", "phone", "tv", "game", "movie",
            "book", "graduation", "medical", "heart", "pet", "running", "clothes", "scissors",
            "gift", "cash", "card", "chart", "briefcase", "people",
            "tools", "sofa", "document", "other", "plus",
            "wallet", "bank", "coin",
        ])
    }

    @Test func everyDefaultIconIsAKnownCode() {
        let icons = HouseholdDefaults.wallets().map(\.icon) + HouseholdDefaults.categories().map(\.icon)
        #expect(!icons.isEmpty)
        for icon in icons {
            #expect(IconCode(rawValue: icon) != nil, "\(icon)")
        }
    }
}
