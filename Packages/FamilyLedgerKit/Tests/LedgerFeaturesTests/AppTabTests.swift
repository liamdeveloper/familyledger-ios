import Testing
@testable import LedgerFeatures

struct AppTabTests {
    @Test func tabsAreInDisplayOrder() {
        #expect(AppTab.allCases == [.transactions, .reports, .budgets, .wallets, .settings])
    }

    @Test(arguments: AppTab.allCases)
    func everyTabHasTitleAndIcon(tab: AppTab) {
        #expect(!tab.title.isEmpty)
        #expect(!tab.systemImage.isEmpty)
    }
}
