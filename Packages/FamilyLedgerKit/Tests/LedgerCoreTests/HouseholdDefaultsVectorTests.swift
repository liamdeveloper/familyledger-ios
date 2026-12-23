import Foundation
import Testing
@testable import LedgerCore

/// Every app must create the same household, so the defaults are also written down as JSON.
struct HouseholdDefaultsVectorTests {
    struct File: Decodable {
        struct StoredHousehold: Decodable {
            let name: String
            let currencyCode: String
        }

        struct StoredWallet: Decodable, Equatable {
            let name: String
            let icon: String
            let initialBalance: Int64
        }

        struct StoredCategory: Decodable, Equatable {
            let name: String
            let kind: TransactionKind
            let icon: String
            let colorHex: String
            let children: [StoredCategory]
        }

        let household: StoredHousehold
        let wallets: [StoredWallet]
        let categories: [StoredCategory]
    }

    let file: File

    init() throws {
        file = try VectorFile.load("household-defaults")
    }

    @Test func householdMatchesFile() {
        let household = Household(name: HouseholdDefaults.name(), ownerId: Fixtures.user, memberIds: [Fixtures.user])
        #expect(household.name == file.household.name)
        #expect(household.currencyCode == file.household.currencyCode)
    }

    @Test func walletsMatchFile() {
        let wallets = HouseholdDefaults.wallets()
        #expect(wallets.map {
            File.StoredWallet(name: $0.name, icon: $0.icon, initialBalance: $0.initialBalance.minorUnits)
        } == file.wallets)
        #expect(wallets.allSatisfy { !$0.isArchived && $0.transactionsTotal == .zero })
    }

    @Test func categoriesMatchFile() {
        let categories = HouseholdDefaults.categories()

        func stored(under parentId: LedgerCore.Category.ID?) -> [File.StoredCategory] {
            categories.filter { $0.parentId == parentId }.map {
                File.StoredCategory(
                    name: $0.name, kind: $0.kind, icon: $0.icon, colorHex: $0.colorHex, children: stored(under: $0.id)
                )
            }
        }

        #expect(stored(under: nil) == file.categories)
        #expect(categories.allSatisfy { $0.isDefault && !$0.isArchived })
    }

    /// The comparison above only sees categories it can reach from the top level.
    @Test func everyDefaultParentIsValid() {
        let categories = HouseholdDefaults.categories()
        let tree = CategoryTree(categories)
        for category in categories where category.parentId != nil {
            #expect(tree.parent(of: category) != nil, "\(category.name)")
        }
    }
}
