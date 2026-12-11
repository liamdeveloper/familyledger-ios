import Testing
@testable import LedgerCore

struct LedgerCoreTests {
    @Test func appNameIsSet() {
        #expect(LedgerCore.appName == "FamilyLedger")
    }
}
